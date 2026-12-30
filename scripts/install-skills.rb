#!/usr/bin/env -S RBENV_VERSION=3.3.12 ruby
# frozen_string_literal: true

required_ruby_engine = "ruby"
required_ruby_version = "3.3.12"
unless required_ruby_engine == RUBY_ENGINE && required_ruby_version == RUBY_VERSION
  warn "#{File.basename($PROGRAM_NAME)}: CRuby #{required_ruby_version} is required; detected #{RUBY_DESCRIPTION}"
  warn "#{File.basename($PROGRAM_NAME)}: resolved interpreter: #{RbConfig.ruby}"
  warn "#{File.basename($PROGRAM_NAME)}: select the required Ruby (rbenv is the supported user setup) and retry"
  exit 1
end

require_relative "skill-scopes"

# Read-only. The shell owns locking and publication. A failed inspection must
# never be interpreted as permission to replace an installed tree.
module SkillInstall
  class Error < StandardError; end

  ROOT = File.expand_path("..", __dir__)

  module_function

  def difference(source, target, relative = ".")
    expected = File.lstat(source)
    actual = File.lstat(target)
    return "type differs at #{relative}" unless expected.ftype == actual.ftype
    if expected.mode != actual.mode
      return "mode differs at #{relative}: source %o, installed %o" % [expected.mode & 0o7777, actual.mode & 0o7777]
    end

    if expected.directory?
      names = Dir.children(source).sort
      installed = Dir.children(target).sort
      if names != installed
        return "file list differs at #{relative}: missing #{names - installed}, extra #{installed - names}"
      end
      names.each do |name|
        child = (relative == ".") ? name : File.join(relative, name)
        reason = difference(File.join(source, name), File.join(target, name), child)
        return reason if reason
      end
    elsif expected.file?
      return "content differs at #{relative}" unless expected.size == actual.size && File.binread(source) == File.binread(target)
    else
      raise Error, "unsupported source entry: #{source}"
    end
    nil
  end

  def installed_entry(path)
    File.lstat(path)
  rescue Errno::ENOENT
    nil
  end

  def classify(name, path, owned, local)
    entry = installed_entry(path)
    if local
      if entry && !owned
        raise Error, "repository-local skill also exists in the user scope: #{name}"
      end
      return [:repo, nil]
    end
    return [:install, "missing installed directory: #{path}"] unless entry

    reason = if entry.symlink?
      "installed directory is a symlink: #{path}"
    else
      difference(File.join(ROOT, "skills", name), path)
    end
    if reason && !owned
      raise Error, "#{name}: #{reason}\ninstall.sh: refusing to replace unowned user-scoped skill: #{path}; " \
        "source skill '#{name}' is absent from the prior managed manifest. Move the differing target and rerun ./install.sh"
    end
    return [:replace, reason] if reason

    [owned ? :keep : :adopt, nil]
  end

  def plan(scopes, target, managed, check:)
    actions = []
    errors = []
    raise Error, "duplicate managed skill in manifest" unless managed.uniq == managed

    users = scopes.select { |_, scope| scope == "user" }.keys
    scopes.each do |name, scope|
      owned = managed.include?(name)
      action, reason = classify(name, File.join(target, name), owned, scope == "repo")
      actions << [action, name]
      errors << "#{name}: #{reason}" if reason
      if scope == "user" && !owned
        errors << "user-scoped source skill missing from managed manifest: #{name}"
      end
    end
    (managed - users).each do |name|
      actions << [:remove, name]
      errors << "manifest contains skill outside the user scope: #{name}"
    end
    actions << [:manifest, "update"] if users != managed
    if check
      raise Error, errors.join("\ninstall.sh: ") unless errors.empty?
    else
      actions.each { |action, name| puts "#{action}\t#{name}" }
    end
  end

  def verify_stage(stage, names)
    names.each do |name|
      reason = difference(File.join(ROOT, "skills", name), File.join(stage, name))
      raise Error, "staged #{name}: #{reason}" if reason
    end
  end
end

begin
  case ARGV
  in ["scopes"]
    SkillScopes.read(SkillInstall::ROOT)
  in [("plan" | "check") => mode, target, *names]
    SkillInstall.plan(SkillScopes.read(SkillInstall::ROOT), target, names, check: mode == "check")
  in ["verify-stage", stage, *names] unless names.empty?
    SkillInstall.verify_stage(stage, names)
  else
    abort "Usage: install-skills.rb scopes | plan|check TARGET [MANAGED...] | verify-stage STAGE NAME..."
  end
rescue SkillInstall::Error, SkillScopes::Error, SystemCallError => e
  abort "install.sh: #{e.message}"
end
