# frozen_string_literal: true

# codex-workflows: internal-skill-script: Loaded by retro-state.rb for optional synchronization.

module RetroState
  class Store
    # Only protocol documents travel. The local configuration, lock, historical
    # counters, snapshots and unrelated files never enter an exchange.
    def documents
      (STATE_DIRS + VERIFICATION_DIRS).each_with_object({}) do |dir, records|
        Dir.glob("*.md", base: File.join(root, dir)).each do |name|
          relative = File.join(dir, name)
          path = File.join(root, relative)
          validate_state_path!(path)
          raise Error, "linked record: #{relative}" if File.symlink?(path)
          id = File.basename(name, ".md")
          raise Error, "ambiguous identity: #{id}" if records.key?(id)

          records[id] = [relative, File.read(path, encoding: "UTF-8")]
        end
      end
    end

    def install_documents(records, old = {})
      records.each do |id, (relative, content)|
        next if old[id] == [relative, content]

        destination = File.join(root, relative)
        previous = old[id]&.first
        if previous == relative
          replace_write(destination, content)
        else
          exclusive_write(destination, content)
          File.unlink(File.join(root, previous)) if previous
        end
      end
    end

    def exchange_config
      File.join(root, ".exchange.json")
    end

    def save_exchange(settings)
      replace_write(exchange_config, JSON.generate(settings))
    end

    def check_exchange_location
      refuse_git_worktree!
    end

    def coordinate(&block)
      ensure_initialized
      with_state_lock(&block)
    end
  end

  class Exchange
    SETUP = %w[exchange-init exchange-preview exchange-join].freeze
    COMMANDS = SETUP + %w[exchange-status exchange-send exchange-start exchange-finish]
    WRITES = %w[close-papercut process reconsider record-verification process-verification
      record-accepted update-accepted record-ledger close-ledger record-audit].freeze
    MACHINE = /\A[a-z][a-z0-9_-]{0,31}\z/
    BATCH = /\A(\d{8})-([a-f0-9]{64})\.json\z/
    RENAME_RETRY_DELAYS = [0.5, 1.0].freeze
    INTAKE = "retrospectives/inbox"
    DIRECTORIES = STATE_DIRS + VERIFICATION_DIRS

    def self.configured?(store)
      File.exist?(store.exchange_config) || File.symlink?(store.exchange_config)
    end

    def self.load(store, input = nil)
      path = input || store.exchange_config
      raise Error, "exchange configuration cannot be a link" if File.symlink?(path)
      settings = JSON.parse(File.read(path, encoding: "UTF-8"))
      keys = input ? %w[directory machine] : %w[directory head machine]
      valid = settings.is_a?(Hash) && settings.keys.sort == keys &&
        settings["machine"].is_a?(String) && MACHINE.match?(settings["machine"]) &&
        settings["directory"].is_a?(String) && settings["directory"].start_with?("/") &&
        (input || BATCH.match?(settings["head"].to_s))
      unless valid
        raise Error, "expected absolute directory and lowercase machine alias in exchange configuration"
      end
      new(store, settings)
    rescue JSON::ParserError
      raise Error, "invalid exchange configuration JSON"
    end

    def initialize(store, settings)
      @store = store
      @machine = settings.fetch("machine")
      @head = settings["head"]
      @dir = File.realpath(settings.fetch("directory"))
      if (store.root + "/").start_with?(@dir + "/") || (@dir + "/").start_with?(store.root + "/")
        raise Error, "state and exchange must be separate directories"
      end
      store.check_exchange_location
      Store.new(@dir).check_exchange_location
    end

    # No symlinks or user-supplied paths in the exchange format.
    def path(*parts)
      parts.reduce(@dir) do |parent, part|
        child = File.join(parent, part)
        raise Error, "unexpected link in exchange: #{part}" if File.symlink?(child)
        marker = File.join(child, ".git")
        if File.exist?(marker)
          raise Error, "unexpected Git marker in exchange: #{marker.delete_prefix(@dir + "/")}"
        end
        child
      end
    end

    def children(*parts)
      Dir.children(path(*parts)).reject do |name|
        %w[.DS_Store desktop.ini Thumbs.db].include?(name) || name.match?(/\A\.tmp-[a-f0-9]{24}\z/)
      end.sort
    end

    def publish(destination, text)
      temporary = File.join(File.dirname(destination), ".tmp-#{SecureRandom.hex(12)}")
      File.open(temporary, "wx", 0o600) do |file|
        file.write(text)
        file.fsync
      end
      # A mounted sync folder can briefly deny the rename after close. Reuse the
      # flushed file and check for a competing publication on every attempt.
      delays = RENAME_RETRY_DELAYS.dup
      begin
        if File.exist?(destination) || File.symlink?(destination)
          raise Error, "exchange destination already exists"
        end
        File.rename(temporary, destination)
      rescue Errno::EACCES
        raise if delays.empty?
        sleep(delays.shift)
        retry
      end
    ensure
      File.unlink(temporary) if temporary && File.exist?(temporary)
    end

    def marker
      file = path("review.json")
      return unless File.exist?(file)
      data = JSON.parse(File.read(file))
      unless data.is_a?(Hash) && MACHINE.match?(data["machine"].to_s) && BATCH.match?(data["head"].to_s)
        raise Error, "invalid review marker"
      end
      data
    rescue JSON::ParserError
      raise Error, "incomplete review marker"
    end

    def check_layout
      raise Error, "unexpected exchange entries or conflicted copies" unless (children - %w[machines shared review.json]).empty?
      machines = children("machines")
      raise Error, "unexpected machine directory" unless machines.all? { |m| MACHINE.match?(m) }
      raise Error, "machine missing from exchange" if @head && !machines.include?(@machine)
      machines
    end

    def batches
      check_layout
      files = children("shared")
      files.each_with_index do |file, index|
        match = BATCH.match(file)
        raise Error, "missing or competing review batches at #{index + 1}" unless match && match[1].to_i == index + 1
      end
      raise Error, "missing shared history or stale copy" if files.empty? || (@head && !files.include?(@head))
      files
    end

    def history(files)
      docs = {}
      base = {}
      parent = nil
      files.each do |name|
        content = File.read(path("shared", name), encoding: "UTF-8")
        raise Error, "incomplete or damaged review batch" unless Digest::SHA256.hexdigest(content) == BATCH.match(name)[2]
        batch = JSON.parse(content)
        unless batch.is_a?(Hash) && batch.fetch("parent", false) == parent &&
            batch["records"].is_a?(Hash) && MACHINE.match?(batch["machine"].to_s)
          raise Error, "invalid or divergent review history"
        end
        batch["records"].each do |id, entry|
          unless /\A(?:(?:RC|PC|VP)-\d{8}T\d{6}Z|(?:SCR|SD|LE|LA)-\d{8})-[a-f0-9]{6}\z/.match?(id) &&
              entry.is_a?(Array) && entry.size == 2 && entry.all?(String) &&
              DIRECTORIES.include?(File.dirname(entry.first)) && entry.first == "#{File.dirname(entry.first)}/#{id}.md"
            raise Error, "invalid shared document"
          end
          docs[id] = entry
        end
        parent = name
        base = docs.dup if name == @head
      end
      [docs, base]
    rescue JSON::ParserError
      raise Error, "invalid review batch JSON"
    end

    def append(files, records)
      return files.last if records.empty? && files.any?

      content = JSON.generate(parent: files.last, machine: @machine, records: records)
      name = format("%08d-%s.json", files.size + 1, Digest::SHA256.hexdigest(content))
      publish(path("shared", name), content)
      name
    end

    def observation(id, entry)
      data, body = RetroState.parse_document(entry.last, label: id)
      RetroState.validate_candidate(data, body, label: id, routed: true)
      raise Error, "wrong observation identity" unless data["candidate_id"] == id && data["record_type"] == "observation"
      data
    end

    def send_observation(file)
      id = File.basename(file, ".md")
      raise Error, "invalid observation filename" unless /\ARC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/.match?(id)
      raise Error, "linked local observation" if File.symlink?(file)
      content = File.read(file, encoding: "UTF-8")
      observation(id, [file, content])
      destination = path("machines", @machine, "#{id}.md")
      return if File.exist?(destination) && File.read(destination) == content
      publish(destination, content)
    end

    # The archive wins only when the original evidence is exactly the same.
    def merge(docs, id, entry)
      current = docs[id]
      if !current || current == entry
        docs[id] = entry
        return
      end
      inbox, archive = [current, entry].sort_by { |pair| pair.first.include?("/inbox/") ? 0 : 1 }
      if inbox.first.include?("/inbox/") && archive.first == inbox.first.sub("/inbox/", "/archive/")
        original = RetroState.parse_document(inbox.last, label: id).first
        reviewed = RetroState.parse_document(archive.last, label: id).first
        if original["intake_digest"] && original["intake_digest"] == reviewed["intake_digest"]
          docs[id] = archive
          return
        end
      end
      raise Error, "conflicting record #{id} — preserve both copies and reconcile"
    end

    def incoming(docs)
      check_layout.to_h do |machine|
        names = children("machines", machine)
        names.each do |name|
          raise Error, "unexpected capture or conflicted copy" unless /\ARC-\d{8}T\d{6}Z-[a-f0-9]{6}\.md\z/.match?(name)
          id = File.basename(name, ".md")
          entry = ["#{INTAKE}/#{name}", File.read(path("machines", machine, name), encoding: "UTF-8")]
          observation(id, entry)
          merge(docs, id, entry)
        end
        [machine, names.size]
      end
    end

    def combine(files)
      docs, base = history(files)
      local = @store.documents
      local.each do |id, entry|
        next if entry == base[id] || entry == docs[id]
        if @head && !entry.first.start_with?("#{INTAKE}/")
          raise Error, "unpublished local change #{id}"
        end
        merge(docs, id, entry)
      end
      counts = incoming(docs)
      [docs, local, counts]
    end

    def stage(docs)
      Dir.mktmpdir("learning-view") do |directory|
        view = Store.new(directory)
        view.init
        view.install_documents(docs)
        view.validate
        yield view if block_given?
      end
    end

    def save(head)
      @store.save_exchange(directory: @dir, machine: @machine, head: head)
      @head = head
    end

    def setup(command)
      @store.validate
      local = @store.documents
      if command == "exchange-init"
        raise Error, "use an empty private folder for initial publication" unless children.empty?
        %w[shared machines].each { |name| Dir.mkdir(path(name), 0o700) }
        Dir.mkdir(path("machines", @machine), 0o700)
        save(append([], local))
      else
        files = batches
        raise Error, "machine alias already in use" if check_layout.include?(@machine)
        raise Error, "another review is open" if marker
        docs, _, counts = combine(files)
        stage(docs) { puts JSON.generate(local: local.size, combined: docs.size, captures: counts) }
        return if command == "exchange-preview"
        raise Error, "exchange changed during join" unless files == batches && !marker
        Dir.mkdir(path("machines", @machine), 0o700)
        published = history(files).first
        head = append(files, docs.reject { |id, entry| published[id] == entry })
        @store.install_documents(docs, local)
        @store.validate
        save(head)
      end
      puts "Exchange configured. Local publication complete. Cloud delivery unverified."
    end

    def send_pending(files)
      docs = history(files).first
      incoming(docs)
      @store.documents.each do |id, entry|
        next unless entry.first.start_with?("#{INTAKE}/") && !docs.key?(id)
        # Legacy candidates travel in the next authorized review batch.
        next if RetroState.parse_document(entry.last, label: id).first["record_type"] == "candidate"

        send_observation(File.join(@store.root, entry.first))
      end
    end

    def start(files)
      raise Error, "a review is already open" if marker
      @store.validate
      send_pending(files)
      docs, local, = combine(files)
      if docs != local
        stage(docs)
        @store.install_documents(docs, local)
        @store.validate
      end
      save(files.last) if @head != files.last
      raise Error, "history changed before review" unless files == batches
      File.open(path("review.json"), "wx", 0o600) do |file|
        file.write(JSON.generate(machine: @machine, head: files.last, started: Time.now.utc.strftime("%FT%TZ")))
      end
      puts "Review open on #{@machine} at #{files.size}. Run exchange-finish after processing."
    rescue Errno::EEXIST
      raise Error, "review marker or record already exists"
    end

    def matching_review?(active, files)
      active && active["machine"] == @machine && active["head"] == @head && @head == files.last
    end

    def require_review(files)
      unless matching_review?(marker, files)
        raise Error, "no matching review or changed history — check exchange-status and use exchange-start before processing"
      end
    end

    def finish(files)
      active = marker
      @store.validate
      published = history(files).first
      local = @store.documents
      # A crash can leave the marker after the batch reached disk. Only finish
      # that publication when the entire result still matches this machine.
      if files.size > 1 && active && active["machine"] == @machine &&
          active["head"] == files[-2] && [files[-2], files.last].include?(@head) &&
          local == published && files == batches && marker == active
        save(files.last)
        File.unlink(path("review.json"))
        puts "Confirmed prior publication and closed review. Cloud delivery unverified."
        return
      end
      require_review(files)
      raise Error, "missing previously published records" unless (published.keys - local.keys).empty?
      changes = local.reject { |id, entry| published[id] == entry }
      require_review(batches)
      save(append(files, changes)) if changes.any?
      raise Error, "review changed during publication" unless marker == active && batches.last == @head
      File.unlink(path("review.json"))
      puts "Review closed. #{changes.size} changed records published locally. Cloud delivery unverified."
    end

    def run(command)
      return setup(command) if SETUP.include?(command)
      files = batches
      case command
      when "exchange-start" then start(files)
      when "exchange-finish" then finish(files)
      when "exchange-send"
        send_pending(files)
        puts "Capture retry complete. Cloud delivery unverified."
      when "exchange-status"
        docs = history(files).first
        active = marker
        local = @store.documents
        known = docs.keys | local.keys if matching_review?(active, files)
        counts = incoming(docs)
        puts JSON.generate(machine: @machine, reviews: files.size, head: files.last, local_head: @head,
          review: active, captures: counts, local_only: (local.keys - docs.keys).size,
          incoming_outside_review: known && (docs.keys - known).size,
          cloud_delivery: "unverified")
      end
    end

    def read(command, include_incoming: false)
      files = batches
      if WRITES.include?(command)
        require_review(files)
        return yield @store
      end
      active = marker
      if active && active["machine"] == @machine
        require_review(files)
        if include_incoming
          docs = @store.documents
          incoming(docs)
          return stage(docs) { |view| yield view }
        end
        if command == "review-queue"
          warn "Showing the active review only. Use --include-incoming to preview later observations."
        end
        return yield @store
      end
      warn "Review in progress on #{active["machine"]}. Reading last published history." if active
      if @head == files.last && %w[verification-context verification-opportunities accepted-records].include?(command)
        return yield @store
      end
      docs, local, = combine(files)
      return yield @store if local == docs
      @store.validate if command == "validate"

      stage(docs) { |view| yield view }
    end
  end
end
