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

    format, width, height, space, profiles = image_info(path, '-auto-orient')
    raise Error, 'the source must be a web-ready JPEG' unless format == 'JPEG'
    tagged = profiles.to_s.split(',').include?('icc')
    if !tagged && (space != 'sRGB' || source_space != 'srgb')
      raise Error, 'untagged RGB sources require source_colour_space: srgb'
    end

    width, height = Integer(width), Integer(height)
    sizes = widths.uniq.select { |size| size < width }.sort
    key = Digest::SHA256.hexdigest(JSON.generate([Digest::SHA256.file(path).hexdigest, @recipe, source_space, sizes]))
    sources = { width => source }
    files = {}
    generated = 0

    sizes.each do |size|
      cache_file = File.join(@cache, key, "#{size}.jpg")
      unless valid_variant?(cache_file, size)
        generate_variant(path, cache_file, size, tagged)
        generated += 1
      end
      output_file = "assets/generated/photos/#{key}/#{size}.jpg"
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

  def image_info(path, *operations)
    run(path, *operations, '-format', "%m\n%w\n%h\n%[colorspace]\n%[profiles]", 'info:').split("\n")
  end

  def valid_variant?(path, size)
    return false unless File.file?(path)

    format, width, = image_info(path)
    format == 'JPEG' && width == size.to_s && run(path, 'icc:-') == @p3
  rescue Error
    false
  end

  def generate_variant(source, destination, size, tagged)
    directory = File.dirname(destination)
    FileUtils.mkdir_p(directory)
    Dir.mktmpdir('.export-', directory) do |staging|
      output = File.join(staging, "#{size}.jpg")
      input_profile = tagged ? [] : ['-profile', SRGB_PROFILE]
      run(source, '-auto-orient', *input_profile, '-profile', P3_PROFILE,
          '-resize', "#{size}x>", '-strip', '-profile', P3_PROFILE,
          '-quality', '85', output)
      raise Error, "encoder did not produce a #{size}px Display P3 JPEG" unless valid_variant?(output, size)

      File.rename(output, destination)
    end
  end
end
