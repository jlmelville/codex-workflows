# frozen_string_literal: true

module SkillMetadata
  def self.mentions_skill?(prompt, name)
    prompt.is_a?(String) && prompt.match?(/(?<![\w$-])\$#{Regexp.escape(name)}(?![\w-])/)
  end
end
