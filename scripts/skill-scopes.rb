# frozen_string_literal: true

module SkillScopes
  class Error < StandardError; end

  def self.read(root)
    path = File.join(root, "skill-scopes.tsv")
    scopes = {}
    File.foreach(path, chomp: true).with_index(1) do |line, number|
      name, scope = line.split("\t", 2)
      unless name&.match?(/\A[a-z0-9][a-z0-9-]*\z/) && %w[user repo].include?(scope)
        raise Error, "#{path}:#{number}: expected a skill name, tab and user or repo"
      end
      raise Error, "#{path}:#{number}: duplicate skill #{name}" if scopes.key?(name)

      scopes[name] = scope
    end
    raise Error, "#{path}: empty skill inventory" if scopes.empty?

    source = File.join(root, "skills")
    links = File.join(root, ".agents/skills")
    names = Dir.children(source).select { |name| File.lstat(File.join(source, name)).directory? }
    check_names("source skills", scopes.keys, names)
    repo_names = scopes.select { |_, scope| scope == "repo" }.keys
    entries = File.directory?(links) ? Dir.children(links).reject { |name| name.start_with?(".") } : []
    check_names("repository-local links", repo_names, entries)
    scopes.each_key do |name|
      skill = File.join(source, name, "SKILL.md")
      raise Error, "missing #{skill}" unless File.file?(skill)
    end
    repo_names.each do |name|
      link = File.join(links, name)
      unless File.symlink?(link) && !File.readlink(link).start_with?("/") &&
          File.identical?(link, File.join(source, name))
        raise Error, "#{link}: expected a relative symlink to the canonical source"
      end
    end
    scopes.sort.to_h
  end

  def self.check_names(label, expected, actual)
    missing = expected - actual
    extra = actual - expected
    return if missing.empty? && extra.empty?

    issues = []
    issues << "missing #{missing.sort.join(", ")}" unless missing.empty?
    issues << "unexpected #{extra.sort.join(", ")}" unless extra.empty?
    raise Error, "#{label} disagree with skill-scopes.tsv: #{issues.join("; ")}"
  end
end
