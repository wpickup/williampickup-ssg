require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'

class ResponsiveImages
  class Error < StandardError; end

  PROFILE_DIR = File.join(__dir__, 'profiles')
  SRGB_PROFILE = File.join(PROFILE_DIR, 'sRGB-v4.icc')
  P3_PROFILE = File.join(PROFILE_DIR, 'DisplayP3Compat-v4.icc')
  SOURCE_FORMATS = %w[JPEG PNG WEBP GIF].freeze
  SWAPPED_ORIENTATIONS = %w[LeftTop RightTop RightBottom LeftBottom].freeze

  def initialize(root:)
    @assets = File.realpath(File.join(root, 'assets'))
    @cache = File.join(root, '.responsive-image-cache')
    @command, version = image_magick
    @p3 = File.binread(P3_PROFILE)
    @recipe = [
      version,
      Digest::SHA256.file(__FILE__).hexdigest,
      Digest::SHA256.file(SRGB_PROFILE).hexdigest,
      Digest::SHA256.hexdigest(@p3),
    ]
  end

  def prepare(photo)
    config = photo.responsive_image
    raise Error, 'responsive_image must be a mapping' unless config.is_a?(Hash)

    source = config['source']
    widths = config['widths']
    source_space = config['source_colour_space']
    unless source.is_a?(String) && source.start_with?('assets/') &&
           widths.is_a?(Array) && !widths.empty? &&
           widths.all? { |width| width.is_a?(Integer) && width.positive? } &&
           [nil, 'srgb'].include?(source_space)
      raise Error, 'use a local assets/ source, positive integer widths, and optional source_colour_space: srgb'
    end
    path = File.realpath(File.join(@assets, source.delete_prefix('assets/')))
    raise Error, 'image source must stay inside assets/' unless path.start_with?(@assets + File::SEPARATOR)

    format, width, height, space, profiles, orientation = image_info(path)
    unless SOURCE_FORMATS.include?(format)
      raise Error, 'the source must be a single-frame JPEG, PNG, WebP, or GIF'
    end
    tagged = profiles.to_s.split(',').include?('icc')
    if !tagged && (!%w[sRGB Gray].include?(space) || source_space != 'srgb')
      raise Error, 'untagged RGB or greyscale sources require source_colour_space: srgb'
    end

    width, height = Integer(width), Integer(height)
    width, height = height, width if SWAPPED_ORIENTATIONS.include?(orientation)
    extension = { 'PNG' => 'png', 'WEBP' => 'webp' }.fetch(format, 'jpg')
    sizes = widths.uniq.select { |size| size < width }.sort
    key = Digest::SHA256.hexdigest(JSON.generate([Digest::SHA256.file(path).hexdigest, @recipe, source_space, sizes]))
    sources = { width => source }
    files = {}
    generated = 0

    sizes.each do |size|
      filename = "#{size}.#{extension}"
      cache_file = File.join(@cache, key, filename)
      unless valid_variant?(cache_file, size)
        input_profile = tagged ? [] : ['-profile', SRGB_PROFILE]
        input_profile = ['-colorspace', 'sRGB', '-type', 'TrueColor', *input_profile] if !tagged && space == 'Gray'
        generate_variant(path, cache_file, size, input_profile)
        generated += 1
      end
      output_file = "assets/generated/photos/#{key}/#{filename}"
      sources[size] = output_file
      files[output_file] = cache_file
    end

    warn "#{photo.slug}: generated #{generated}, reused #{sizes.length - generated}"
    { 'width' => width, 'height' => height, 'sources' => sources, 'files' => files }
  rescue Error, SystemCallError => error
    raise Error, "#{photo.slug}: #{error.message}"
  end

  private

  def image_magick
    %w[magick convert].each do |command|
      output, status = Open3.capture2e(command, '-version')
      next unless status.success? && output.start_with?('Version: ImageMagick')
      raise Error, 'ImageMagick needs Little CMS (lcms) support' unless output.match?(/\blcms\b/)

      return [command, output]
    rescue Errno::ENOENT
      next
    end
    raise Error, 'Install ImageMagick with Little CMS support to generate responsive images'
  end

  def run(*args)
    output, diagnostics, status = Open3.capture3(@command, *args, binmode: true)
    raise Error, diagnostics.strip unless status.success?

    output
  end

  def probe_options(path)
    # The WebP decoder only exposes ICC data after a full read.
    File.extname(path).downcase == '.webp' ? [] : ['-ping']
  end

  def image_info(path)
    info = run(*probe_options(path), path, '-format', "%m|%w|%h|%[colorspace]|%[profiles]|%[orientation]\n", 'info:')
    raise Error, 'animated images must use their original source' unless info.lines.length == 1

    info.chomp.split('|', -1)
  end

  def valid_variant?(path, size)
    return false unless File.file?(path)

    format, width, = image_info(path)
    expected = { '.jpg' => 'JPEG', '.png' => 'PNG', '.webp' => 'WEBP' }.fetch(File.extname(path))
    format == expected && width == size.to_s && run(*probe_options(path), path, 'icc:-') == @p3
  rescue Error
    false
  end

  def generate_variant(source, destination, size, input_profile)
    directory = File.dirname(destination)
    FileUtils.mkdir_p(directory)
    Dir.mktmpdir('.export-', directory) do |staging|
      output = File.join(staging, File.basename(destination))
      metadata = if File.extname(output) == '.png'
        ['+profile', '!icc,*', '-define', 'png:exclude-chunk=sRGB,gAMA,cHRM']
      else
        ['-strip', '-profile', P3_PROFILE]
      end
      run(source, '-auto-orient', *input_profile, '-profile', P3_PROFILE,
          '-resize', "#{size}x>", *metadata, '-quality', '85', output)
      raise Error, "encoder did not produce a #{size}px Display P3 image" unless valid_variant?(output, size)

      File.rename(output, destination)
    end
  end
end
