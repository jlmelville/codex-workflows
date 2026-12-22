# frozen_string_literal: true

require "yaml"

module SkillMetadata
  class Error < StandardError; end

  def self.frontmatter(text, path)
    yaml = text[/\A---\r?\n(.*?)^---[ \t]*\r?$/m, 1]
    raise Error, "#{path}: missing or malformed YAML frontmatter" unless yaml

    data = YAML.safe_load(yaml)
    raise Error, "#{path}: frontmatter must be a YAML mapping" unless data.is_a?(Hash)

    data
  rescue Psych::Exception => e
    raise Error, "#{path}: invalid YAML frontmatter: #{e.message.lines.first.strip}"
  end

  def self.mentions_skill?(prompt, name)
    prompt.is_a?(String) && prompt.match?(/(?<![\w$-])\$#{Regexp.escape(name)}(?![\w-])/)
  end
end
