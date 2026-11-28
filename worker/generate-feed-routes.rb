#!/usr/bin/env ruby

require 'json'
require 'uri'
require 'yaml'

data = YAML.safe_load_file(File.expand_path('../_data/blogroll.yml', __dir__))
routes = {}

data.fetch('entries').each do |entry|
  feed = entry['feed']
  next if feed.nil? || feed.empty?

  urls = [feed, *entry.fetch('feed_redirects', [])]
  urls.each do |url|
    uri = URI.parse(url)
    unless uri.is_a?(URI::HTTP) && uri.host && uri.userinfo.nil? && uri.fragment.nil?
      abort "Invalid feed route for #{entry.fetch('name')}: #{url}"
    end
  end

  routes[feed] = (routes.fetch(feed, []) + urls.drop(1)).uniq
end

output = "// Generated from _data/blogroll.yml by worker/generate-feed-routes.rb.\n"
output << "export default #{JSON.pretty_generate(routes.sort.to_h)};\n"
File.write(File.join(__dir__, 'feed-routes.js'), output)
