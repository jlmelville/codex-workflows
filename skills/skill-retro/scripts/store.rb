# frozen_string_literal: true

# codex-workflows: internal-skill-script: Local state and transitions used by retro-state.rb.

module RetroState
  class Store
    attr_reader :root

    def initialize(root, fault_injector: nil)
      raise MissingStateRoot, "#{STATE_ENV} is not set" if RetroState.blank?(root)

      @root = canonical_root(root)
      @fault_injector = fault_injector
      dangerous_roots = [File::SEPARATOR, File.expand_path("~")]
      raise Error, "state root is too broad: #{@root}" if dangerous_roots.include?(@root)
    end

    def init
      refuse_git_worktree!
      validate_state_layout!
      FileUtils.mkdir_p(root, mode: 0o700)
      File.chmod(0o700, root)
      (STATE_DIRS + VERIFICATION_DIRS).each do |relative|
        path = File.join(root, relative)
        FileUtils.mkdir_p(path, mode: 0o700)
        File.chmod(0o700, path)
      end
      version_path = File.join(root, "state-version")
      exclusive_write(version_path, "#{SCHEMA_VERSION}\n") unless File.exist?(version_path)
      validate_version
      root
    end

    def show(record_ids)
      ensure_initialized
      records = record_ids.uniq.map do |id|
        unless id.match?(/\A(?:(?:RC|PC|VP)-\d{8}T\d{6}Z|(?:SCR|SD|LE|LA)-\d{8})-[a-f0-9]{6}\z/)
          raise Error, "invalid record ID: #{id}"
        end
        paths = (STATE_DIRS + VERIFICATION_DIRS).map { |dir| File.join(root, dir, "#{id}.md") }
          .select { |path| File.file?(path) }
        raise Error, "record not found: #{id}" if paths.empty?
        raise Error, "record ID is ambiguous: #{id}" unless paths.one?

        path = paths.first
        data, body = read_state_document(path)
        {"id" => id, "path" => path.delete_prefix(root + File::SEPARATOR),
         "frontmatter" => data, "body" => body}
      end
      {"root" => root, "records" => records}
    end

    def prepare_decision(id, verdict, rationale: nil)
      if !rationale.nil? && (!rationale.is_a?(String) || rationale.strip.empty?)
        raise Error, "reviewed rationale must be a non-empty string"
      end
      record = show([id]).fetch("records").first
      data = record.fetch("frontmatter")
      body = record.fetch("body")
      path = File.join(root, record.fetch("path"))
      reviewed_at = Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ")
      case id
      when /\ARC-/
        archived = path == candidate_path("archive", id)
        unless archived || path == candidate_path("inbox", id)
          raise Error, "candidate must be in inbox or archive: #{id}"
        end
        RetroState.validate_candidate(data, body, label: path, routed: true, archived: archived)
        if archived
          unless data.fetch("triage").fetch("verdict") == "defer"
            raise Error, "candidate is not currently deferred: #{id}"
          end
          unless reviewed_at > data.fetch("triage").fetch("reviewed_at")
            raise Error, "replacement decision timestamp must be newer than the current triage"
          end
        end
        id_field = "candidate_id"
        verdicts = VERDICTS
        template = RetroState.decision_template
      when /\AVP-/
        unless path == verification_path("inbox", id)
          raise Error, "verification proposal must be in inbox: #{id}"
        end
        RetroState.validate_verification_proposal(data, body, label: path, routed: true)
        raise Error, "resume reviewed submission with record-verification --id #{id}" if data.key?("review")
        id_field = "verification_proposal_id"
        verdicts = VERIFICATION_PROPOSAL_VERDICTS
        template = RetroState.verification_decision_template
      else
        raise Error, "prepare-decision requires a candidate or verification proposal ID"
      end
      raise Error, "record identity does not match #{id}" unless data[id_field] == id
      raise Error, "verdict must be one of #{verdicts.join(", ")}" unless verdicts.include?(verdict)

      decision, = RetroState.parse_document(template)
      decision[id_field] = id
      decision["verdict"] = verdict
      decision["reviewed_at"] = reviewed_at
      decision["rationale"] = rationale || ""
      if data["record_type"] == "observation" && %w[accept split].include?(verdict)
        decision["evidence_lineage"] = ""
        decision["evidence_lineage_note"] = ""
      end
      if id_field == "candidate_id" && verdict != "defer"
        DEFERRAL_FIELDS.each { |field| decision.delete(field) }
      end
      RetroState.render_document(decision, "")
    end

    def prepare_verification(id, verification)
      unless VERIFICATION_PROPOSAL_STATES.include?(verification)
        raise Error, "proposed verification must be one of #{VERIFICATION_PROPOSAL_STATES.join(", ")}"
      end
      # Context retrieval also accepts proposal IDs; preparation must bind an accepted ID directly.
      accepted_path(id)
      context = verification_context(record_ids: [id]).fetch("records").first
      accepted = context.fetch("accepted").fetch("frontmatter")
      pending_ids = context.fetch("pending_verification_proposal_ids")
      pending = context.fetch("verification_proposals")
        .select { |record| pending_ids.include?(record.fetch("id")) }.map { |record| record.fetch("frontmatter") }
      draft, = RetroState.parse_document(RetroState.verification_proposal_template)
      draft["target_accepted_id"] = id
      draft["proposed_verification"] = verification
      %w[title source_scope verification_basis opportunity_match claim observation redaction_review].each do |field|
        draft[field] = ""
      end
      draft["decisive_evidence"] = []
      draft["what_is_false"] = "" if verification == "contradicted"
      if verification == "supported" && (accepted.fetch("verification") == "supported" ||
          pending.any? { |proposal| proposal.fetch("proposed_verification") == "supported" })
        draft["supplemental_reason"] = ""
      end
      validate_verification_target_state!(accepted, draft)
      now = Time.now.utc
      draft["review"] = {"verification_proposal_id" => unique_verification_id("VP-#{now.strftime("%Y%m%dT%H%M%SZ")}"),
                         "verdict" => "apply", "rationale" => "", "reviewed_at" => now.strftime("%Y-%m-%dT%H:%M:%SZ"),
                         "close_observation_ids" => []}
      prior = accepted.slice(
        "accepted_id", "destination", "expected_behavior", "verification_opportunity",
        "verification", "verification_basis", "applied_verification_proposal_ids"
      ).merge("pending_verification_proposals" => pending.map do |proposal|
        proposal.slice("verification_proposal_id", "proposed_verification", "claim")
      end)
      notes = <<~TEXT
        Complete every blank field, curate evidence, and review redaction before record-verification.
        Read applied and pending evidence through verification-context before judging supplementation.
        Preparation writes no state, supplies no evidence claim, and does not establish eligibility
        at submission time. These comments are discarded automatically on submission.

        Target context:
        #{YAML.dump(prior).rstrip}
      TEXT
      comments = notes.lines.map { |line| "# #{line}" }.join
      RetroState.render_document(draft, "").sub(/\A---\n/) { "---\n#{comments}\n" }
    end

    def prepare_accepted(record_ids, commits)
      raise Error, "prepare-accepted requires candidate IDs and public commit SHAs" if record_ids.empty? || commits.empty?
      commits = commits.map(&:downcase).uniq
      unless commits.all? { |commit| commit.match?(COMMIT_HASH_PATTERN) }
        raise Error, "prepare-accepted requires hexadecimal commit SHAs of 7 to 40 characters"
      end

      records = show(record_ids).fetch("records")
      candidates = records.map { |record| validate_archived_candidate_record(record) }
      ancestry = candidates.to_h { |candidate| [candidate.fetch("candidate_id"), candidate] }
      source_records = records.to_h { |record| [record.fetch("id"), record] }
      resolve_candidate = lambda do |id|
        next unless id.match?(/\ARC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/) && File.file?(candidate_path("archive", id))

        source_records[id] = show([id]).fetch("records").first
        ancestry[id] = validate_archived_candidate_record(source_records.fetch(id))
      end
      candidates.each do |candidate|
        unless accepted_publication_expected?(candidate.fetch("triage"), ancestry, uncertain: false, &resolve_candidate)
          raise Error, "candidate has no accepted publication outcome: #{candidate.fetch("candidate_id")}"
        end
      end

      draft, = RetroState.parse_document(RetroState.accepted_template)
      draft["originating_candidate_ids"] = records.map { |record| record.fetch("id") }
      draft["implementation_commits"] = commits
      %w[
        source_report_summary expected_behavior observed_behavior trigger non_trigger
        destination verification_opportunity redaction_review
      ].each { |field| draft[field] = "" }
      draft["decisive_evidence"] = []
      context = ancestry.values.map do |candidate|
        candidate.slice(
          "candidate_id", "title", "evidence_lineage", "evidence_lineage_note",
          "observation", "decisive_evidence", "proposed_destination", "triage"
        ).merge("context" => source_records.fetch(candidate.fetch("candidate_id")).fetch("body"))
      end
      notes = <<~TEXT
        Complete the blank outcome fields, curate decisive evidence, and review redaction before
        submitting with record-accepted. Verify the supplied public commits and final destination.
        Defaults remain accepted and unverified; source publication alone establishes no benefit.
        These preparation comments are discarded automatically when the record is stored.

        Prior candidate context:
        This context preserves intake evidence and reviewed triage. Proposed destinations may have
        been narrowed during review. It does not establish the implemented outcome or verification.

        #{YAML.dump(context).rstrip}
      TEXT
      comments = notes.lines.map { |line| "# #{line}" }.join
      RetroState.render_document(draft, "# Accepted candidate\n").sub(/\A---\n/) { "---\n#{comments}\n" }
    end

    def prepare_accepted_update(id, commits: [], destination: nil)
      if !destination.nil? && (!destination.is_a?(String) || destination.strip.empty?)
        raise Error, "destination must be a non-empty string"
      end
      record = validate_accepted_record(show([id]).fetch("records").first)
      data = record.fetch("frontmatter")
      body = record.fetch("body")
      unless commits.empty?
        data["implementation_commits"] = (data.fetch("implementation_commits") + commits.map(&:downcase)).uniq
      end
      data["destination"] = destination unless destination.nil?
      RetroState.validate_accepted(data, body, label: id, assigned: true) unless commits.empty? && destination.nil?

      RetroState.render_document(RetroState.without_keys(data, "accepted_id", "accepted_at"), body)
    end

    def snapshot
      raise Error, "state root does not exist: #{root}" unless Dir.exist?(root)
      refuse_git_worktree!
      entries = {}
      visit = lambda do |directory|
        Dir.children(directory).sort.each do |name|
          path = File.join(directory, name)
          relative = path.delete_prefix(root + File::SEPARATOR)
          stat = File.lstat(path)
          entries[relative] = if stat.symlink?
            {"kind" => "symlink", "target" => File.readlink(path)}
          elsif stat.directory?
            {"kind" => "directory"}
          elsif stat.file?
            {"kind" => "file", "sha256" => Digest::SHA256.file(path).hexdigest}
          else
            raise Error, "unsupported filesystem entry: #{relative}"
          end
          visit.call(path) if stat.directory?
        end
      end
      visit.call(root)
      {"snapshot_version" => 1, "root" => root, "entries" => entries.sort.to_h}
    end

    def compare(input_path, allowed_paths: [], allowed_actions: [])
      text = (input_path == "-") ? $stdin.read : File.read(input_path, encoding: "UTF-8")
      before = JSON.parse(text)
      unless before.is_a?(Hash) && before["snapshot_version"] == 1 &&
          before["root"] == root && before["entries"].is_a?(Hash)
        raise Error, "snapshot must have version 1, this state root, and an entries mapping"
      end
      before.fetch("entries").each do |path, entry|
        validate_relative_path!(path)
        valid = case entry.is_a?(Hash) && entry["kind"]
        when "directory" then entry.keys == ["kind"]
        when "file" then entry.keys.sort == %w[kind sha256] && entry["sha256"].is_a?(String) && entry["sha256"].match?(/\A[a-f0-9]{64}\z/)
        when "symlink" then entry.keys.sort == %w[kind target] && entry["target"].is_a?(String)
        end
        raise Error, "invalid snapshot entry: #{path}" unless valid
      end
      allowed_paths.each { |path| validate_relative_path!(path) }
      allowed_paths += allowed_actions.flat_map do |action|
        operation, id = action.split(":", 2)
        raise Error, "expected --allow-action ACTION:ID" unless id

        paths = case operation
        when "process"
          [candidate_path("inbox", id), candidate_path("archive", id),
            state_lock_path]
        when "close-papercut"
          [papercut_path("inbox", id), papercut_path("archive", id)]
        when "reconsider"
          [candidate_path("archive", id), state_lock_path]
        when "record-accepted"
          [accepted_path(id)]
        when "update-accepted"
          [accepted_path(id), state_lock_path]
        when "process-verification"
          archive = verification_path("archive", id)
          record = show([id]).fetch("records").first
          unless File.join(root, record.fetch("path")) == archive
            raise Error, "process-verification allowance requires a completed archived proposal: #{id}"
          end
          proposal = validate_verification_record(record).fetch("frontmatter")
          footprint = [verification_path("inbox", id), archive, state_lock_path]
          if proposal.fetch("triage").fetch("verdict") == "apply"
            target = validate_accepted_record(show([proposal.fetch("target_accepted_id")]).fetch("records").first)
            footprint << File.join(root, target.fetch("path"))
          end
          footprint
        else
          raise Error, "unsupported comparison action: #{operation}; see compare --help"
        end
        paths.map do |path|
          path.delete_prefix(root + File::SEPARATOR)
        end
      end
      previous = before.fetch("entries")
      current = snapshot.fetch("entries")
      added = (current.keys - previous.keys).sort
      removed = (previous.keys - current.keys).sort
      modified = (previous.keys & current.keys).select { |path| previous[path] != current[path] }.sort
      changed = (added + removed + modified).sort
      unexpected = changed - allowed_paths
      {"root" => root, "unchanged" => changed.empty?, "matches" => unexpected.empty?,
       "added" => added, "removed" => removed, "modified" => modified, "unexpected" => unexpected}
    rescue JSON::ParserError => e
      raise Error, "invalid snapshot JSON: #{e.message}"
    end

    def validate_relative_path!(path)
      unless path.is_a?(String) && !path.include?("\0") &&
          path.split("/", -1).none? { |part| ["", ".", ".."].include?(part) }
        raise Error, "expected an exact state-root-relative path: #{path.inspect}"
      end
    end

    def route(input_path, document: nil)
      init
      data, body = document || RetroState.read_document(input_path)
      data = data.dup
      RetroState.validate_candidate(data, body, label: input_path, routed: false)
      validate_candidate_supersession!(data)

      now = Time.now.utc
      id = unique_id("RC-#{now.strftime("%Y%m%dT%H%M%SZ")}")
      data["candidate_id"] = id
      data["created_at"] = now.strftime("%Y-%m-%dT%H:%M:%SZ")
      intake = RetroState.without_keys(data, "intake_digest")
      data["intake_digest"] = Digest::SHA256.hexdigest(RetroState.render_document(intake, body))
      output = RetroState.render_document(data, body)
      destination = File.join(root, "retrospectives", "inbox", "#{id}.md")
      exclusive_write(destination, output)
      destination
    end

    def pending
      pending_candidates.map { |path, data| [data.fetch("candidate_id"), data.fetch("title"), path] }
    end

    def pending_verifications
      ensure_initialized
      pending_verification_records.map do |path, data|
        [
          data.fetch("verification_proposal_id"),
          data.fetch("target_accepted_id"),
          data.fetch("proposed_verification"),
          data.fetch("title"),
          path
        ]
      end
    end

    def papercuts(archive: false)
      ensure_initialized
      area = archive ? "archive" : "inbox"
      Dir.glob(File.join(root, "papercuts", area, "*.md")).sort.map do |path|
        data, body = read_state_document(path)
        RetroState.validate_papercut(data, body, label: path, routed: true, archived: archive)
        observation = data.fetch("observation").gsub(/\s+/, " ").strip
        [data.fetch("papercut_id"), data.fetch("kind"), data.fetch("impact"), observation, path]
      end
    end

    def close_papercut(papercut_id, outcome:, rationale:, related_papercut_id: nil, related_candidate_id: nil)
      ensure_initialized
      source = papercut_path("inbox", papercut_id)
      raise Error, "papercut not found in inbox: #{papercut_id}" unless File.file?(source)

      data, body = read_state_document(source)
      RetroState.validate_papercut(data, body, label: source, routed: true)
      closure = {
        "outcome" => outcome,
        "rationale" => rationale,
        "closed_at" => Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ")
      }
      closure["related_papercut_id"] = related_papercut_id if related_papercut_id
      closure["related_candidate_id"] = related_candidate_id if related_candidate_id
      RetroState.validate_papercut_closure(closure, papercut_id, source)
      validate_papercut_reference!(closure)

      destination = papercut_path("archive", papercut_id)
      if File.file?(destination)
        verify_matching_papercut_archive(destination, data, body, closure)
      else
        data["closure"] = closure
        exclusive_write(destination, RetroState.render_document(data, body))
        operation_checkpoint(:papercut_archive_written)
      end
      File.unlink(source)
      destination
    end

    def process(candidate_id, decision_path)
      ensure_initialized
      with_state_lock do
        source = candidate_path("inbox", candidate_id)
        raise Error, "candidate not found in inbox: #{candidate_id}" unless File.file?(source)

        candidate, body = read_state_document(source)
        RetroState.validate_candidate(candidate, body, label: source, routed: true)
        decision, decision_body = RetroState.read_document(decision_path)
        RetroState.validate_decision(decision, decision_body, label: decision_path, expected_id: candidate_id)

        triage = RetroState.without_keys(decision, "schema_version", "record_type")
        triage["notes"] = decision_body.rstrip unless decision_body.strip.empty?
        candidate["triage"] = triage
        validate_candidate_supersession!(candidate)
        RetroState.validate_candidate(candidate, body, label: source, routed: true, archived: true)
        archive_candidate(candidate, body)
      end
    end

    def process_verification(proposal_id, decision_path)
      ensure_initialized
      with_state_lock do
        source = verification_path("inbox", proposal_id)
        raise Error, "verification proposal not found in inbox: #{proposal_id}" unless File.file?(source)

        proposal, body = read_state_document(source)
        RetroState.validate_verification_proposal(proposal, body, label: source, routed: true)
        raise Error, "verification identity does not match #{proposal_id}" unless proposal["verification_proposal_id"] == proposal_id
        if proposal.key?("review")
          raise Error, "resume reviewed submission with record-verification --id #{proposal_id}"
        end
        decision, decision_body = RetroState.read_document(decision_path)
        RetroState.validate_verification_decision(decision, decision_body, label: decision_path, expected_id: proposal_id)
        validate_verification_sources!(proposal)
        target = read_verification_target(proposal)
        destination = complete_verification(proposal, body, decision, target, decision_body)
        File.unlink(source)
        destination
      end
    end

    def record_verification(input_path = nil, proposal_id: nil, reject: false, acknowledge_closures: [], rationale: nil)
      resolving = reject || acknowledge_closures.any?
      if resolving
        raise Error, "resolution requires --id without --file" if input_path || !proposal_id
        raise Error, "choose rejection or closure acknowledgment" if reject && acknowledge_closures.any?
        RetroState.require_fields({"rationale" => rationale}, ["rationale"], "verification resolution")
      elsif rationale
        raise Error, "rationale requires an explicit verification resolution"
      end
      input = RetroState.read_document(input_path) if input_path
      if input
        RetroState.validate_verification_proposal(*input, label: input_path, routed: false)
        raise Error, "record-verification requires a prepared review" unless input.first.key?("review")
        proposal_id = input.first.fetch("review").fetch("verification_proposal_id")
      end
      ensure_initialized
      with_state_lock do
        inbox = verification_path("inbox", proposal_id)
        archive = verification_path("archive", proposal_id)
        validate_state_path!(inbox)
        validate_state_path!(archive)
        source = File.file?(archive) ? archive : inbox
        if File.file?(source)
          proposal, body = read_state_document(source)
          RetroState.validate_verification_proposal(proposal, body, label: source, routed: true, archived: source == archive)
          raise Error, "reviewed verification identity does not match #{proposal_id}" unless proposal["verification_proposal_id"] == proposal_id
          if source == archive && File.file?(inbox)
            pending, pending_body = read_state_document(inbox)
            RetroState.validate_verification_proposal(pending, pending_body, label: inbox, routed: true)
            unless pending == RetroState.without_keys(proposal, "triage") && pending_body == body
              raise Error, "verification archive differs from stored intake: #{proposal_id}"
            end
          end
          if input && RetroState.render_document(*input) != RetroState.render_document(
            RetroState.without_keys(proposal, "verification_proposal_id", "created_at", "intake_digest", "triage"), body
          )
            raise Error, "reviewed submission differs from stored verification: #{proposal_id}"
          end
        else
          raise Error, "reviewed verification not found: #{proposal_id}" unless input
          proposal, body = input
        end
        raise Error, "record-verification requires a reviewed submission" unless proposal.key?("review")
        target = read_verification_target(proposal)
        applied = target.fetch(1).fetch("applied_verification_proposal_ids", []).include?(proposal_id)
        decision = RetroState.stringify_keys(proposal.fetch("triage", proposal.fetch("review")))
        if File.file?(archive) && (decision["verdict"] == "apply") != applied
          raise Error, "archived reviewed verification conflicts with accepted metadata: #{proposal_id}"
        end
        if reject
          raise Error, "applied verification cannot be rejected" if applied
          if decision["verdict"] == "reject"
            raise Error, "rejection differs from stored resolution" unless decision["rationale"] == rationale
          else
            decision.merge!("verdict" => "reject", "rationale" => rationale,
              "reviewed_at" => Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ"), "close_observation_ids" => [])
          end
        end
        if acknowledge_closures.any?
          raise Error, "closure acknowledgment requires applied verification" unless applied
          unless acknowledge_closures.uniq == acknowledge_closures &&
              (acknowledge_closures - proposal.fetch("review").fetch("close_observation_ids")).empty?
            raise Error, "acknowledgment must select distinct planned observation closures"
          end
          verify_applied_proposal!(target.fetch(1), proposal)
        end
        reviewed = proposal.merge("triage" => decision)
        closures = validate_verification_sources!(reviewed, acknowledge_closures: acknowledge_closures, rationale: rationale)
        RetroState.validate_verification_proposal(reviewed, body, label: source, routed: true, archived: true) if resolving
        unless File.file?(source)
          validate_verification_target_state!(target.fetch(1), proposal)
          validate_pending_support!(proposal)
          proposal = proposal.merge("verification_proposal_id" => proposal_id,
            "created_at" => proposal.fetch("review").fetch("reviewed_at"))
          proposal["intake_digest"] = Digest::SHA256.hexdigest(RetroState.render_document(proposal, body))
          ensure_verification_dirs
          exclusive_write(inbox, RetroState.render_document(proposal, body))
          operation_checkpoint(:verification_submission_written)
        end
        if File.file?(archive) && proposal["triage"] != decision
          replace_write(archive, RetroState.render_document(reviewed, body))
          operation_checkpoint(:verification_resolution_written)
        end
        destination = complete_verification(proposal, body, decision, target)
        closures.each_value do |candidate, candidate_body|
          archive_candidate(candidate, candidate_body)
          operation_checkpoint(:verification_observation_closed)
        end
        File.unlink(inbox) if File.file?(inbox)
        destination
      end
    end

    def reconsider(candidate_id, decision_path)
      ensure_initialized
      with_state_lock do
        path = candidate_path("archive", candidate_id)
        raise Error, "candidate not found in archive: #{candidate_id}" unless File.file?(path)

        candidate, body = read_state_document(path)
        RetroState.validate_candidate(candidate, body, label: path, routed: true, archived: true)
        current_triage = candidate.fetch("triage")
        unless current_triage.fetch("verdict") == "defer"
          raise Error, "candidate is not currently deferred: #{candidate_id}"
        end

        decision, decision_body = RetroState.read_document(decision_path)
        RetroState.validate_decision(decision, decision_body, label: decision_path, expected_id: candidate_id)
        unless decision.fetch("reviewed_at") > current_triage.fetch("reviewed_at")
          raise Error, "replacement decision must be newer than the current triage"
        end

        replacement = RetroState.without_keys(decision, "schema_version", "record_type")
        replacement["notes"] = decision_body.rstrip unless decision_body.strip.empty?
        candidate["triage_history"] = candidate.fetch("triage_history", []) + [current_triage]
        candidate["triage"] = replacement
        validate_candidate_supersession!(candidate)
        RetroState.validate_candidate(candidate, body, label: path, routed: true, archived: true)
        replace_write(path, RetroState.render_document(candidate, body))
        path
      end
    end

    def record_accepted(input_path)
      ensure_initialized
      data, body = RetroState.read_document(input_path)
      RetroState.validate_accepted(
        data,
        body,
        label: input_path,
        assigned: false,
        strict_contradiction: true
      )
      missing = data.fetch("originating_candidate_ids").reject do |id|
        File.file?(candidate_path("archive", id))
      end
      raise Error, "accepted record references candidates not in archive: #{missing.join(", ")}" unless missing.empty?

      supersedes_ids = data.fetch("originating_candidate_ids").map do |candidate_id|
        archive_path = candidate_path("archive", candidate_id)
        candidate, candidate_body = read_state_document(archive_path)
        RetroState.validate_candidate(
          candidate,
          candidate_body,
          label: archive_path,
          routed: true,
          archived: true
        )
        candidate.dig("triage", "supersedes_accepted_id") || candidate["supersedes_accepted_id"]
      end.compact.uniq.sort
      supplied_supersedes_ids = data.fetch("supersedes_accepted_ids", []).sort
      if data.key?("supersedes_accepted_ids") && supplied_supersedes_ids != supersedes_ids
        raise Error, "accepted record supersedes_accepted_ids do not match originating candidates"
      end
      unless supersedes_ids.empty?
        data["supersedes_accepted_ids"] = supersedes_ids
        RetroState.validate_accepted(
          data,
          body,
          label: input_path,
          assigned: false,
          strict_contradiction: true
        )
      end
      validate_accepted_external_references!(data)

      now = Time.now.utc
      id = unique_id("SCR-#{now.strftime("%Y%m%d")}")
      data["accepted_id"] = id
      data["accepted_at"] = now.strftime("%Y-%m-%dT%H:%M:%SZ")
      output = RetroState.render_document(data, body)
      destination = accepted_path(id)
      exclusive_write(destination, output)
      destination
    end

    def update_accepted(accepted_id, input_path)
      ensure_initialized
      with_state_lock do
        path = accepted_path(accepted_id)
        raise Error, "accepted record not found: #{accepted_id}" unless File.file?(path)

        current, current_body = read_state_document(path)
        RetroState.validate_accepted(current, current_body, label: path, assigned: true)
        replacement, body = RetroState.read_document(input_path)
        RetroState.validate_accepted(
          replacement,
          body,
          label: input_path,
          assigned: false,
          strict_contradiction: true
        )
        RetroState.validate_accepted_transition(current, replacement, accepted_id)
        %w[verification verification_basis].each do |field|
          unless replacement[field] == current[field]
            raise Error, "accepted record #{field} changes require process-verification"
          end
        end
        validate_accepted_external_references!(replacement, accepted_id: accepted_id)

        replacement["accepted_id"] = current.fetch("accepted_id")
        replacement["accepted_at"] = current.fetch("accepted_at")
        replacement["implementation_commits"] =
          (current.fetch("implementation_commits") + replacement.fetch("implementation_commits")).uniq
        RetroState.validate_accepted(replacement, body, label: input_path, assigned: true)
        replace_write(path, RetroState.render_document(replacement, body))
        path
      end
    end

    def accepted_records_query(destinations: [], texts: [], active_supported: false)
      ensure_initialized
      if destinations.empty? && texts.empty?
        raise Error, "accepted-records requires --destination TEXT or --text TEXT"
      end
      if (destinations + texts).any? { |query| query.strip.empty? }
        raise Error, "accepted-records filters must not be blank"
      end

      destination_queries = destinations.map(&:downcase).uniq
      text_queries = texts.map(&:downcase).uniq
      accepted_records(include_body: true).each_with_object([]) do |(path, data, body), rows|
        if active_supported
          next unless %w[accepted implemented].include?(data["disposition"])
          next unless data["verification"] == "supported"
        end
        recorded_destination = data.fetch("destination")
        next unless destination_queries.empty? || destination_queries.any? { |query| recorded_destination.downcase.include?(query) }

        searchable = [
          data.fetch("accepted_id"),
          *data.fetch("originating_candidate_ids"),
          *data.fetch("implementation_commits"),
          data.fetch("source_report_summary"),
          data.fetch("expected_behavior"),
          data.fetch("observed_behavior"),
          *data.fetch("decisive_evidence"),
          data.fetch("trigger"),
          data.fetch("non_trigger"),
          recorded_destination,
          data.fetch("verification_opportunity"),
          body
        ].join("\n").downcase
        next unless text_queries.empty? || text_queries.any? { |query| searchable.include?(query) }

        rows << [
          data.fetch("accepted_id"),
          data.fetch("disposition"),
          data.fetch("verification"),
          recorded_destination.gsub(/\s+/, " ").strip,
          data.fetch("expected_behavior").gsub(/\s+/, " ").strip,
          path
        ]
      end
    end

    def verification_context(destinations: [], record_ids: [], texts: [], compact: false, limit: 20, offset: 0)
      ensure_initialized
      if destinations.empty? == record_ids.empty?
        raise Error, "verification-context requires destinations or record IDs, separately"
      end
      documents = {}
      read = ->(id) { documents[id] ||= show([id]).fetch("records").first }
      validated_proposals = {}
      proposal = ->(id) { validated_proposals[id] ||= validate_verification_record(read.call(id)) }
      read_pending = lambda do
        Dir.glob(File.join(root, "verifications", "inbox", "*.md")).sort
          .map { |path| proposal.call(File.basename(path, ".md")) }
          .group_by { |record| record.fetch("frontmatter").fetch("target_accepted_id") }
      end
      unless record_ids.empty?
        unless texts.empty? && !compact
          raise Error, "text filters and compact output apply only to destination discovery"
        end
        selected = show(record_ids).fetch("records")
        documents.merge!(selected.to_h { |record| [record.fetch("id"), record] })
        proposals = selected.select { |record| record.fetch("id").start_with?("VP-") }
        proposals.each { |record| proposal.call(record.fetch("id")) }
        target_ids = selected.map do |record|
          record.fetch("id").start_with?("VP-") ? record.fetch("frontmatter").fetch("target_accepted_id") : record.fetch("id")
        end
        records = target_ids.uniq.map { |id| validate_accepted_record(read.call(id)) }
        proposals_by_target = proposals.group_by { |record| record.fetch("frontmatter").fetch("target_accepted_id") }
        pending = read_pending.call
        details = records.map do |record|
          id = record.fetch("id")
          data = record.fetch("frontmatter")
          validate_accepted_external_references!(data, accepted_id: id, &proposal)
          applied_ids = data.fetch("applied_verification_proposal_ids", [])
          selected_proposals = proposals_by_target.fetch(id, [])
          selected_proposals.each do |proposal|
            if proposal.dig("frontmatter", "triage", "verdict") == "apply" && !applied_ids.include?(proposal.fetch("id"))
              raise Error, "verification target does not reference applied proposal: #{proposal.fetch("id")}"
            end
          end
          applied = applied_ids.map { |proposal_id| proposal.call(proposal_id) }
          pending_proposals = pending.fetch(id, [])
          {
            "accepted" => record,
            "verification_proposals" => (selected_proposals + applied + pending_proposals)
              .uniq { |item| item.fetch("id") },
            "selected_verification_proposal_ids" => selected_proposals.map { |item| item.fetch("id") },
            "applied_verification_proposal_ids" => applied_ids,
            "pending_verification_proposal_ids" => pending_proposals.map { |item| item.fetch("id") }
          }.merge(verification_claim_summary(data, &proposal))
        end
        return {"root" => root, "mode" => "detail", "records" => details}
      end

      if destinations.any? { |destination| destination.strip.empty? }
        raise Error, "verification-context destinations must not be blank"
      end
      if texts.any? { |text| text.strip.empty? }
        raise Error, "verification-context text filters must not be blank"
      end
      unless limit.is_a?(Integer) && limit.positive? && offset.is_a?(Integer) && offset >= 0
        raise Error, "verification-context requires a positive limit and nonnegative offset"
      end
      queries = destinations.map(&:downcase).uniq
      text_queries = texts.map(&:downcase).uniq
      matches = Dir.glob(File.join(root, "retrospectives", "accepted", "*.md")).sort
        .map { |path| validate_accepted_record(read.call(File.basename(path, ".md"))) }
        .select do |record|
        data = record.fetch("frontmatter")
        %w[accepted implemented].include?(data["disposition"]) &&
          queries.any? { |query| data.fetch("destination").downcase.include?(query) } &&
          (text_queries.empty? || text_queries.any? do |query|
            %w[expected_behavior verification_opportunity].any? { |field| data.fetch(field).downcase.include?(query) }
          end)
      end
      pending = compact ? {} : read_pending.call
      records = matches.drop(offset).first(limit).map do |record|
        id = record.fetch("id")
        data = record.fetch("frontmatter")
        validate_accepted_external_references!(data, accepted_id: id, &proposal)
        claims = verification_claim_summary(data, compact: compact, &proposal)
        if compact
          next data.slice("destination", "expected_behavior", "verification", "verification_basis")
            .merge("id" => id).merge(claims)
        end
        summary = data.slice(
          "disposition", "verification", "verification_basis", "destination",
          "expected_behavior", "verification_opportunity"
        )
        summary.merge(claims).merge(
          "id" => id,
          "path" => record.fetch("path"),
          "applied_verification_proposal_ids" => data.fetch("applied_verification_proposal_ids", []),
          "pending_verification_proposals" => pending.fetch(id, []).map do |proposal|
            proposal.fetch("frontmatter").slice("verification_proposal_id", "proposed_verification", "claim")
          end
        )
      end
      next_offset = offset + records.length
      {
        "root" => root, "mode" => "discovery", "destinations" => destinations.uniq, "texts" => texts.uniq,
        "total" => matches.length, "limit" => limit, "offset" => offset,
        "next_offset" => (next_offset < matches.length) ? next_offset : nil,
        "records" => records
      }
    end

    def record_ledger(input_path)
      ensure_initialized
      data, body = RetroState.read_document(input_path)
      RetroState.validate_ledger_entry(data, body, label: input_path, assigned: false)
      now = Time.now.utc
      id = unique_auxiliary_id("LE", "ledgers")
      data["ledger_id"] = id
      data["created_at"] = now.strftime("%Y-%m-%dT%H:%M:%SZ")
      RetroState.validate_ledger_entry(data, body, label: input_path, assigned: true)
      destination = ledger_path(id)
      exclusive_write(destination, RetroState.render_document(data, body))
      destination
    end

    def close_ledger(ledger_id, rationale:)
      ensure_initialized
      with_state_lock do
        path = ledger_path(ledger_id)
        raise Error, "ledger not found: #{ledger_id}" unless File.file?(path)

        blocking_accepted_id = accepted_records.find do |_accepted_path, accepted|
          accepted.dig("contradiction", "residual_ledger_id") == ledger_id &&
            !RetroState.contradiction_resolved?(accepted)
        end&.last&.fetch("accepted_id")
        if blocking_accepted_id
          raise Error,
            "ledger remains responsible for unresolved contradicted record: #{blocking_accepted_id}"
        end

        data, body = read_state_document(path)
        RetroState.validate_ledger_entry(data, body, label: path, assigned: true)
        raise Error, "ledger is already closed: #{ledger_id}" unless data["status"] == "open"

        closed_at = Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ")
        data["status"] = "closed"
        data["last_reviewed"] = closed_at
        data["closure"] = {
          "rationale" => rationale,
          "closed_at" => closed_at
        }
        RetroState.validate_ledger_entry(data, body, label: path, assigned: true)
        replace_write(path, RetroState.render_document(data, body))
        path
      end
    end

    def review_queue
      ensure_initialized
      rows = []

      pending_candidates.each do |path, data|
        kind = data.fetch("record_type")
        title = data.fetch("title").gsub(/\s+/, " ").strip
        rows << [kind, data.fetch("candidate_id"), "Review #{kind}: #{title}", path]
      end
      papercuts.each do |papercut_id, _kind, _impact, observation, path|
        rows << ["papercut", papercut_id, "Review papercut: #{observation}", path]
      end
      pending_verification_records.each do |path, proposal|
        trigger = if proposal.key?("review")
          "Resume reviewed verification and selected observation closures with record-verification."
        else
          "Adjudicate proposed #{proposal.fetch("proposed_verification")} evidence for #{proposal.fetch("target_accepted_id")}."
        end
        rows << ["verification-proposal", proposal.fetch("verification_proposal_id"), trigger, path]
      end

      accepted = accepted_records
      published_candidate_ids = accepted.flat_map do |_path, data|
        data.fetch("originating_candidate_ids")
      end
      candidates = archived_candidates
      candidates_by_id = candidates.to_h do |_path, data|
        [data.fetch("candidate_id"), data]
      end

      candidates.each do |path, data|
        triage = data.fetch("triage")
        candidate_id = data.fetch("candidate_id")
        if triage["verdict"] == "defer"
          rows << ["deferred", candidate_id, triage.fetch("review_trigger"), path]
        elsif accepted_publication_expected?(triage, candidates_by_id) &&
            !published_candidate_ids.include?(candidate_id)
          trigger = "Publish the accepted outcome and record accepted metadata for this candidate origin."
          rows << ["accepted-publication", candidate_id, trigger, path]
        end
      end

      open_ledgers = Dir.glob(File.join(root, "ledgers", "*.md")).sort.filter_map do |path|
        data, body = read_state_document(path)
        RetroState.validate_ledger_entry(data, body, label: path, assigned: true)
        [path, data] if data["status"] == "open"
      end

      accepted.each do |path, data|
        next unless data["verification"] == "contradicted"
        next if RetroState.contradiction_resolved?(data)
        residual_id = data.dig("contradiction", "residual_ledger_id")
        next if residual_id && open_ledgers.any? { |ledger_pathname, _ledger| ledger_pathname == ledger_path(residual_id) }

        trigger = "Review the contradiction: retain with rationale, correct or remove guidance, or assign a residual ledger."
        rows << ["contradiction", data.fetch("accepted_id"), trigger, path]
      end

      Dir.glob(File.join(root, "drafts", "*.md")).sort.each do |path|
        data, body = read_state_document(path)
        RetroState.validate_draft(data, body, label: path, assigned: true)
        next unless %w[open revised].include?(data["status"])

        rows << ["draft", data.fetch("draft_id"), data.fetch("review_trigger"), path]
      end

      open_ledgers.each do |path, data|
        rows << ["ledger", data.fetch("ledger_id"), data.fetch("review_trigger"), path]
      end

      cadence = artifact_audit_status(candidate_rows: candidates)
      if cadence.fetch(:due)
        trigger = "#{cadence.fetch(:archives_since)} retained observations first reviewed since the last completed artifact audit"
        rows << ["artifact-audit", "repository", trigger, cadence.fetch(:last_audit_path, "-")]
      end

      rows
    end

    def accepted_publication_expected?(triage, candidates_by_id, visited_ids = [], uncertain: true, &resolve_candidate)
      verdict = triage.fetch("verdict")
      return true if %w[accept split].include?(verdict)
      return false unless verdict == "merge"

      related_ids = triage.fetch("related_candidate_ids", [])
      return uncertain if related_ids.empty?

      related_ids.any? do |id|
        next false if visited_ids.include?(id)

        related = candidates_by_id[id] || resolve_candidate&.call(id)
        related ? accepted_publication_expected?(
          related.fetch("triage"),
          candidates_by_id,
          visited_ids + [id],
          uncertain: uncertain,
          &resolve_candidate
        ) : uncertain
      end
    end

    def verification_opportunities(destination: nil)
      ensure_initialized
      support = pending_support
      accepted_records.each_with_object([]) do |(path, data), rows|
        next unless %w[accepted implemented].include?(data["disposition"])
        next unless data["verification"] == "unverified"
        if destination && !data.fetch("destination").downcase.include?(destination.downcase)
          next
        end

        rows << [
          data.fetch("accepted_id"),
          data.fetch("destination"),
          data.fetch("verification_opportunity"),
          path,
          support.fetch(data.fetch("accepted_id"), []).map { |proposal|
            "#{proposal.fetch("verification_proposal_id")}:#{proposal.fetch("claim")}"
          }.join(",")
        ]
      end
    end

    def record_audit(input_path)
      ensure_initialized
      with_state_lock do
        data, body = RetroState.read_document(input_path)
        RetroState.validate_learning_audit(data, body, label: input_path, assigned: false)
        data.fetch("unresolved_action_ids").each do |action_id|
          next if action_reference_open?(action_id)

          raise Error, "audit unresolved action is missing or not open: #{action_id}"
        end

        now = Time.now.utc
        id = unique_auxiliary_id("LA", "audits/learning-process")
        data["audit_id"] = id
        data["completed_at"] = now.strftime("%Y-%m-%dT%H:%M:%SZ")
        RetroState.validate_learning_audit(data, body, label: input_path, assigned: true)
        destination = learning_audit_path(id)
        exclusive_write(destination, RetroState.render_document(data, body))
        operation_checkpoint(:audit_record_written)
        destination
      end
    end

    def audits
      ensure_initialized
      learning_audits.map do |path, data|
        [data.fetch("audit_id"), data.fetch("audit_kind"), data.fetch("completed_at"), path]
      end
    end

    def artifact_audit_status(archive_threshold: ARTIFACT_AUDIT_ARCHIVE_THRESHOLD, candidate_rows: nil)
      ensure_initialized
      unless archive_threshold.is_a?(Integer) && archive_threshold.positive?
        raise Error, "artifact audit archive threshold must be a positive integer"
      end

      latest_path, latest = learning_audits
        .select { |_path, data| data["audit_kind"] == "skill-repository" }
        .max_by { |_path, data| data.fetch("completed_at") }
      cutoff = latest&.fetch("completed_at")
      # This reminder uses retained first-review dates, not durable processing totals.
      archives_since = (candidate_rows || archived_candidates).count do |_path, data|
        first_triage = data.fetch("triage_history", []).first || data.fetch("triage")
        !cutoff || first_triage.fetch("reviewed_at") > cutoff
      end
      status = {
        due: archives_since >= archive_threshold,
        archives_since: archives_since,
        archive_threshold: archive_threshold
      }
      if latest
        status[:last_audit_id] = latest.fetch("audit_id")
        status[:last_audit_path] = latest_path
      end
      status
    end

    def validate
      ensure_initialized
      errors = []
      ids = {}
      candidate_rows = []
      verification_rows = []
      verification_ids = {}

      {
        "inbox" => false,
        "archive" => true
      }.each do |area, archived|
        Dir.glob(File.join(root, "retrospectives", area, "*.md")).sort.each do |path|
          data, body = read_state_document(path)
          RetroState.validate_candidate(data, body, label: path, routed: true, archived: archived)
          id = data.fetch("candidate_id")
          errors << "#{path}: filename must be #{id}.md" unless File.basename(path) == "#{id}.md"
          if ids.key?(id)
            errors << "#{path}: duplicate candidate_id also used by #{ids.fetch(id)}"
          else
            ids[id] = path
          end
          candidate_rows << [path, data]
        rescue Error => e
          errors << e.message
        end
      end

      if verification_dirs_present?
        {
          "inbox" => false,
          "archive" => true
        }.each do |area, archived|
          Dir.glob(File.join(root, "verifications", area, "*.md")).sort.each do |path|
            data, body = read_state_document(path)
            RetroState.validate_verification_proposal(
              data,
              body,
              label: path,
              routed: true,
              archived: archived
            )
            id = data.fetch("verification_proposal_id")
            errors << "#{path}: filename must be #{id}.md" unless File.basename(path) == "#{id}.md"
            if verification_ids.key?(id)
              errors << "#{path}: duplicate verification_proposal_id also used by #{verification_ids.fetch(id)}"
            else
              verification_ids[id] = path
            end
            verification_rows << [path, data, archived]
          rescue Error => e
            errors << e.message
          end
        end
      end

      papercut_ids = {}
      archived_papercuts = []
      {
        "inbox" => false,
        "archive" => true
      }.each do |area, archived|
        Dir.glob(File.join(root, "papercuts", area, "*.md")).sort.each do |path|
          data, body = read_state_document(path)
          RetroState.validate_papercut(data, body, label: path, routed: true, archived: archived)
          id = data.fetch("papercut_id")
          errors << "#{path}: filename must be #{id}.md" unless File.basename(path) == "#{id}.md"
          if papercut_ids.key?(id)
            errors << "#{path}: duplicate papercut_id also used by #{papercut_ids.fetch(id)}"
          else
            papercut_ids[id] = path
          end
          archived_papercuts << [path, data] if archived
        rescue Error => e
          errors << e.message
        end
      end

      archived_papercuts.each do |path, data|
        closure = data.fetch("closure")
        if closure["outcome"] == "duplicate" && !papercut_ids.key?(closure["related_papercut_id"])
          errors << "#{path}: related papercut does not exist: #{closure["related_papercut_id"]}"
        end
        if closure["outcome"] == "candidate" && !ids.key?(closure["related_candidate_id"])
          errors << "#{path}: related candidate does not exist: #{closure["related_candidate_id"]}"
        end
      end

      accepted_ids = {}
      accepted_rows = []
      Dir.glob(File.join(root, "retrospectives", "accepted", "*.md")).sort.each do |path|
        data, body = read_state_document(path)
        RetroState.validate_accepted(data, body, label: path, assigned: true)
        id = data.fetch("accepted_id")
        errors << "#{path}: filename must be #{id}.md" unless File.basename(path) == "#{id}.md"
        if accepted_ids.key?(id)
          errors << "#{path}: duplicate accepted_id also used by #{accepted_ids.fetch(id)}"
        else
          accepted_ids[id] = path
        end
        data.fetch("originating_candidate_ids").each do |candidate_id|
          archive_path = candidate_path("archive", candidate_id)
          errors << "#{path}: originating candidate is not archived: #{candidate_id}" unless File.file?(archive_path)
        end
        accepted_rows << [path, data]
      rescue Error => e
        errors << e.message
      end

      candidate_rows.each do |path, data|
        validate_candidate_supersession!(data)
      rescue Error => e
        errors << "#{path}: #{e.message}"
      end
      accepted_rows.each do |path, data|
        data.fetch("supersedes_accepted_ids", []).each do |superseded_id|
          errors << "#{path}: superseded accepted record does not exist: #{superseded_id}" unless accepted_ids.key?(superseded_id)
        end
      end
      verification_rows.each do |path, data, archived|
        begin
          validate_verification_sources!(data)
          if archived && data.key?("review") && data.dig("triage", "verdict") == "apply" &&
              !File.file?(verification_path("inbox", data.fetch("verification_proposal_id"))) &&
              data.fetch("review").fetch("close_observation_ids").any? { |id| File.file?(candidate_path("inbox", id)) }
            raise Error, "completed reviewed verification has an unfinished observation closure"
          end
        rescue Error => e
          errors << "#{path}: #{e.message}"
        end
        target_id = data.fetch("target_accepted_id")
        unless accepted_ids.key?(target_id)
          errors << "#{path}: target accepted record does not exist: #{target_id}"
          next
        end
        next unless archived && data.dig("triage", "verdict") == "apply"

        target = accepted_rows.find { |_accepted_path, accepted| accepted["accepted_id"] == target_id }&.last
        unless target&.fetch("applied_verification_proposal_ids", [])&.include?(data["verification_proposal_id"])
          errors << "#{path}: applied proposal is missing from target accepted metadata"
        end
      end
      accepted_rows.each do |path, data|
        data.fetch("applied_verification_proposal_ids", []).each do |proposal_id|
          proposal_row = verification_rows.find do |_proposal_path, proposal, archived|
            archived && proposal["verification_proposal_id"] == proposal_id
          end
          unless proposal_row
            errors << "#{path}: applied verification proposal is not archived: #{proposal_id}"
            next
          end
          proposal = proposal_row.fetch(1)
          unless proposal.dig("triage", "verdict") == "apply" && proposal["target_accepted_id"] == data["accepted_id"]
            errors << "#{path}: applied verification proposal does not match target: #{proposal_id}"
            next
          end
          verify_applied_proposal!(data, proposal)
        rescue Error => e
          errors << "#{path}: #{e.message}"
        end
      end

      validate_auxiliary_dir(errors, "drafts", "draft_id") do |data, body, path|
        RetroState.validate_draft(data, body, label: path, assigned: true)
      end
      validate_auxiliary_dir(errors, "ledgers", "ledger_id") do |data, body, path|
        RetroState.validate_ledger_entry(data, body, label: path, assigned: true)
      end

      accepted_rows.each do |path, data|
        residual_id = data.dig("contradiction", "residual_ledger_id")
        next unless residual_id

        residual_path = ledger_path(residual_id)
        unless File.file?(residual_path)
          errors << "#{path}: contradiction residual ledger does not exist: #{residual_id}"
          next
        end
        ledger, ledger_body = read_state_document(residual_path)
        RetroState.validate_ledger_entry(ledger, ledger_body, label: residual_path, assigned: true)
        if !RetroState.contradiction_resolved?(data) && ledger["status"] != "open"
          errors << "#{path}: unresolved contradiction requires an open residual ledger: #{residual_id}"
        end
      rescue Error => e
        errors << e.message
      end

      audit_rows = []
      Dir.glob(File.join(root, "audits", "learning-process", "*.md")).sort.each do |path|
        data, body = read_state_document(path)
        RetroState.validate_learning_audit(data, body, label: path, assigned: true)
        id = data.fetch("audit_id")
        errors << "#{path}: filename must be #{id}.md" unless File.basename(path) == "#{id}.md"
        audit_rows << [path, data]
      rescue Error => e
        errors << e.message
      end
      audit_rows.each do |path, data|
        data.fetch("unresolved_action_ids").each do |action_id|
          errors << "#{path}: unresolved action does not exist: #{action_id}" unless action_reference_exists?(action_id)
        end
      end

      raise Error, errors.join("\n") unless errors.empty?

      true
    end

    private

    def verification_claim_summary(accepted, compact: false)
      applied = accepted.fetch("applied_verification_proposal_ids", []).map do |id|
        yield(id).fetch("frontmatter")
      end
      fields = %w[verification_proposal_id claim verification_basis]
      fields << "observation" unless compact
      claims_for = lambda do |state|
        claims = applied.select { |proposal| proposal["proposed_verification"] == state }.map do |proposal|
          proposal.slice(*fields)
        end
        (claims.empty? && accepted["verification"] == state) ? nil : claims
      end
      {
        "supported_claims" => claims_for.call("supported"),
        "contradicted_claims" => claims_for.call("contradicted"),
        "unverified_claims" => accepted["unverified_claims"]
      }
    end

    def validate_accepted_record(record)
      id = record.fetch("id")
      path = File.join(root, record.fetch("path"))
      raise Error, "accepted record must be in retrospectives/accepted: #{id}" unless path == accepted_path(id)

      data = record.fetch("frontmatter")
      RetroState.validate_accepted(data, record.fetch("body"), label: path, assigned: true)
      raise Error, "record identity does not match #{id}" unless data.fetch("accepted_id") == id

      record
    end

    def validate_archived_candidate_record(record)
      id = record.fetch("id")
      path = File.join(root, record.fetch("path"))
      unless path == candidate_path("archive", id)
        raise Error, "prepare-accepted requires archived candidates: #{id}"
      end
      data = record.fetch("frontmatter")
      RetroState.validate_candidate(data, record.fetch("body"), label: path, routed: true, archived: true)
      raise Error, "record identity does not match #{id}" unless data.fetch("candidate_id") == id

      data
    end

    def validate_verification_record(record)
      id = record.fetch("id")
      path = File.join(root, record.fetch("path"))
      archived = path == verification_path("archive", id)
      unless archived || path == verification_path("inbox", id)
        raise Error, "verification proposal must be in verifications/inbox or archive: #{id}"
      end
      RetroState.validate_verification_proposal(
        record.fetch("frontmatter"), record.fetch("body"), label: id, routed: true, archived: archived
      )
      unless record.dig("frontmatter", "verification_proposal_id") == id
        raise Error, "record identity does not match #{id}"
      end

      record
    end

    def validate_candidate_supersession!(candidate)
      [candidate, *candidate.fetch("triage_history", []), candidate.fetch("triage", {})].each do |review|
        supersedes_id = review["supersedes_accepted_id"]
        next unless supersedes_id
        next if File.file?(accepted_path(supersedes_id))

        raise Error, "candidate supersedes missing accepted record: #{supersedes_id}"
      end
    end

    # Context retrieval supplies a reader to share its already validated proposal documents.
    def validate_accepted_external_references!(accepted, accepted_id: nil)
      accepted.fetch("supersedes_accepted_ids", []).each do |superseded_id|
        next if File.file?(accepted_path(superseded_id))

        raise Error, "accepted record supersedes missing accepted record: #{superseded_id}"
      end

      accepted.fetch("applied_verification_proposal_ids", []).each do |proposal_id|
        unless accepted_id
          raise Error, "new accepted records must not claim applied verification proposals"
        end
        proposal_path = verification_path("archive", proposal_id)
        unless File.file?(proposal_path)
          raise Error, "accepted record references unarchived verification proposal: #{proposal_id}"
        end
        record = block_given? ? yield(proposal_id) : validate_verification_record(show([proposal_id]).fetch("records").first)
        unless File.join(root, record.fetch("path")) == proposal_path
          raise Error, "accepted record references unarchived verification proposal: #{proposal_id}"
        end
        proposal = record.fetch("frontmatter")
        unless proposal.dig("triage", "verdict") == "apply" &&
            proposal["target_accepted_id"] == accepted_id
          raise Error, "accepted record references mismatched verification proposal: #{proposal_id}"
        end
        verify_applied_proposal!(accepted, proposal)
      end

      residual_id = accepted.dig("contradiction", "residual_ledger_id")
      return unless residual_id

      residual_path = ledger_path(residual_id)
      unless File.file?(residual_path)
        raise Error, "contradiction residual ledger does not exist: #{residual_id}"
      end
      ledger, ledger_body = read_state_document(residual_path)
      RetroState.validate_ledger_entry(ledger, ledger_body, label: residual_path, assigned: true)
      return if RetroState.contradiction_resolved?(accepted)
      return if ledger["status"] == "open"

      raise Error, "unresolved contradiction requires an open residual ledger: #{residual_id}"
    end

    def read_state_document(path)
      validate_state_path!(path)
      RetroState.read_document(path)
    end

    def validate_state_layout!
      paths = (STATE_DIRS + VERIFICATION_DIRS).map { |relative| File.join(root, relative) }
      (paths + [File.join(root, "state-version"), state_lock_path]).each { |path| validate_state_path!(path) }
    end

    def validate_state_path!(path)
      unless canonical_root(path).start_with?(root + File::SEPARATOR)
        raise Error, "record resolves outside the state root: #{File.basename(path, ".md")}"
      end
      if path == state_lock_path && File.symlink?(path)
        raise Error, "state writer lock must not be a symlink"
      end
    end

    def archive_candidate(candidate, body)
      id = candidate.fetch("candidate_id")
      destination = candidate_path("archive", id)
      created = write_or_verify_archive(destination, RetroState.render_document(candidate, body), record_type: "candidate")
      operation_checkpoint(:candidate_archive_written) if created
      source = candidate_path("inbox", id)
      File.unlink(source) if File.file?(source)
      destination
    end

    def reviewed_observation_closures(proposal, acknowledge_closures: [], rationale: nil)
      review = proposal["review"]
      return {} unless review && proposal.dig("triage", "verdict") != "reject"

      review.fetch("close_observation_ids").to_h do |id|
        inbox = candidate_path("inbox", id)
        archive = candidate_path("archive", id)
        source = File.file?(inbox) ? inbox : archive
        validate_state_path!(archive)
        candidate, body = read_state_document(source)
        RetroState.validate_candidate(candidate, body, label: source, routed: true, archived: source == archive)
        unless candidate["record_type"] == "observation" && candidate["candidate_id"] == id
          raise Error, "closure requires an original observation: #{id}"
        end
        triage = {"candidate_id" => id, "verdict" => "no-change", "reviewed_at" => review.fetch("reviewed_at"),
                  "rationale" => "Review completed with #{review.fetch("verification_proposal_id")}: #{review.fetch("rationale")}",
                  "related_candidate_ids" => []}
        acknowledgment = proposal.dig("triage", "acknowledged_closures", id)
        if acknowledgment || acknowledge_closures.include?(id)
          unless source == archive && !File.file?(inbox) && candidate.dig("triage", "verdict") != "defer" && candidate["triage"] != triage
            raise Error, "acknowledgment requires an observation already completed by another review: #{id}"
          end
          digest = Digest::SHA256.hexdigest(RetroState.render_document(candidate, body))
          if acknowledgment
            raise Error, "acknowledged observation changed: #{id}" unless acknowledgment["record_digest"] == digest
            if acknowledge_closures.include?(id) && acknowledgment["rationale"] != rationale
              raise Error, "acknowledgment differs from stored resolution: #{id}"
            end
          else
            proposal.fetch("triage")["acknowledged_closures"] ||= {}
            proposal["triage"]["acknowledged_closures"][id] = {"rationale" => rationale,
              "reviewed_at" => Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ"), "record_digest" => digest}
          end
          next [id, nil]
        end
        if candidate.key?("triage") && candidate["triage"] != triage
          raise Error, "observation already has a different review: #{id}"
        end
        candidate["triage"] = triage
        RetroState.validate_candidate(candidate, body, label: source, routed: true, archived: true)
        if File.file?(archive) && File.binread(archive) != RetroState.render_document(candidate, body).b
          raise Error, "existing observation archive differs: #{id}"
        end
        [id, [candidate, body]]
      end
    end

    # Callers hold the writer lock and have validated fresh sources and target.
    def complete_verification(proposal, body, decision, target, decision_body = "")
      proposal_id = proposal.fetch("verification_proposal_id")
      triage = RetroState.stringify_keys(RetroState.without_keys(decision, "schema_version", "record_type"))
      triage["notes"] = decision_body.rstrip unless decision_body.strip.empty?
      proposal["triage"] = triage
      output = RetroState.render_document(proposal, body)
      destination = verification_path("archive", proposal_id)
      validate_state_path!(destination)
      write_or_verify_archive(destination, output, record_type: "verification") if File.file?(destination)
      if decision.fetch("verdict") == "apply"
        apply_verification_proposal!(proposal, decision, target)
        operation_checkpoint(:verification_accepted_written)
      else
        _path, accepted, _body = target
        if accepted.fetch("applied_verification_proposal_ids", []).include?(proposal_id)
          raise Error, "verification proposal is already applied; resume with the original apply decision"
        end
      end
      write_or_verify_archive(destination, output, record_type: "verification")
      operation_checkpoint(:verification_archive_written)
      destination
    end

    def apply_verification_proposal!(proposal, decision, target)
      proposal_id = proposal.fetch("verification_proposal_id")
      accepted_pathname, current, body = target
      if current.fetch("applied_verification_proposal_ids", []).include?(proposal_id)
        verify_applied_proposal!(current, proposal)
        return
      end

      validate_verification_target_state!(current, proposal)
      replacement = current.dup
      replacement["observed_behavior"] = if current["verification"] == "supported" &&
          proposal["proposed_verification"] == "supported"
        [current.fetch("observed_behavior"), proposal.fetch("observation")].uniq.join("\n\n")
      else
        proposal.fetch("observation")
      end
      replacement["decisive_evidence"] = (
        current.fetch("decisive_evidence") + proposal.fetch("decisive_evidence")
      ).uniq
      replacement["verification"] = proposal.fetch("proposed_verification")
      replacement["verification_basis"] = proposal.fetch("verification_basis")
      replacement["applied_verification_proposal_ids"] = (
        current.fetch("applied_verification_proposal_ids", []) + [proposal_id]
      )
      if proposal["proposed_verification"] == "contradicted"
        replacement["contradiction"] = {
          "summary" => proposal.fetch("observation"),
          "what_is_false" => proposal.fetch("what_is_false"),
          "recorded_at" => decision.fetch("reviewed_at"),
          "decisive_evidence" => proposal.fetch("decisive_evidence")
        }
      end
      RetroState.validate_accepted(
        replacement,
        body,
        label: accepted_pathname,
        assigned: true,
        strict_contradiction: true
      )
      RetroState.validate_accepted_transition(current, replacement, proposal_id)
      replace_write(accepted_pathname, RetroState.render_document(replacement, body))
    end

    def verify_applied_proposal!(accepted, proposal)
      expected_state = proposal.fetch("proposed_verification")
      if expected_state == "supported"
        return if %w[supported contradicted].include?(accepted["verification"])

        raise Error, "applied supported proposal no longer matches accepted state"
      end
      unless accepted["verification"] == "contradicted"
        raise Error, "applied contradicted proposal no longer matches accepted state"
      end

      unless accepted.dig("contradiction", "what_is_false") == proposal["what_is_false"]
        raise Error, "applied contradiction no longer matches accepted state"
      end
    end

    def validate_verification_sources!(proposal, acknowledge_closures: [], rationale: nil)
      closures = reviewed_observation_closures(proposal, acknowledge_closures: acknowledge_closures, rationale: rationale)
      proposal.fetch("source_observation_ids", []).each do |id|
        # Selected closures validate exact matching archive/inbox recovery copies above.
        next if closures.key?(id)
        record = show([id]).fetch("records").first
        data, body = record.values_at("frontmatter", "body")
        archived = record.fetch("path").split("/").include?("archive")
        if id.start_with?("PC-")
          RetroState.validate_papercut(data, body, label: id, routed: true, archived: archived)
          identity = data["papercut_id"]
        else
          RetroState.validate_candidate(data, body, label: id, routed: true, archived: archived)
          identity = data["candidate_id"]
        end
        raise Error, "source observation identity does not match #{id}" unless identity == id
      end
      closures.compact
    end

    def read_verification_target(proposal)
      record = validate_accepted_record(show([proposal.fetch("target_accepted_id")]).fetch("records").first)
      [File.join(root, record.fetch("path")), record.fetch("frontmatter"), record.fetch("body")]
    end

    def validate_verification_target_state!(accepted, proposal)
      unless %w[accepted implemented].include?(accepted["disposition"])
        raise Error, "verification target disposition is not accepted or implemented"
      end

      proposed_state = proposal.fetch("proposed_verification")
      current_state = accepted.fetch("verification")
      valid = if proposed_state == "supported"
        current_state == "unverified" ||
          (current_state == "supported" && proposal.key?("supplemental_reason"))
      else
        %w[unverified supported].include?(current_state)
      end
      return if valid

      if proposed_state == "supported" && current_state == "supported"
        raise Error, "verification target is already supported; add supplemental_reason only for materially useful evidence"
      end
      raise Error, "verification target state #{current_state} cannot receive proposed #{proposed_state} evidence"
    end

    def pending_verification_records
      return [] unless verification_dirs_present?

      Dir.glob(File.join(root, "verifications", "inbox", "*.md")).sort.map do |path|
        data, body = read_state_document(path)
        RetroState.validate_verification_proposal(data, body, label: path, routed: true)
        [path, data]
      end
    end

    def validate_pending_support!(proposal)
      return unless proposal["proposed_verification"] == "supported" && !proposal.key?("supplemental_reason")
      pending = pending_support.fetch(proposal.fetch("target_accepted_id"), [])
      return if pending.empty?
      ids = pending.map { |item| item.fetch("verification_proposal_id") }
      raise Error, "support already pending: #{ids.join(", ")}; read it and add supplemental_reason only for materially useful evidence"
    end

    def pending_support
      pending_verification_records.map(&:last)
        .select { |proposal| proposal["proposed_verification"] == "supported" }
        .group_by { |proposal| proposal.fetch("target_accepted_id") }
    end

    def write_or_verify_archive(destination, output, record_type:)
      validate_state_path!(destination)
      if File.file?(destination)
        unless File.binread(destination) == output.b
          raise Error, "existing #{record_type} archive differs: #{destination}"
        end
        false
      else
        exclusive_write(destination, output)
        true
      end
    end

    def verify_matching_papercut_archive(destination, intake, body, requested_closure)
      archived, archived_body = read_state_document(destination)
      RetroState.validate_papercut(
        archived,
        archived_body,
        label: destination,
        routed: true,
        archived: true
      )
      archived_intake = RetroState.without_keys(archived, "closure")
      same_intake = archived_body == body && archived_intake == intake
      archived_closure = RetroState.without_keys(archived.fetch("closure"), "closed_at")
      requested = RetroState.without_keys(requested_closure, "closed_at")
      return if same_intake && archived_closure == requested

      raise Error, "existing papercut archive differs: #{destination}"
    end

    def pending_candidates
      ensure_initialized
      Dir.glob(File.join(root, "retrospectives", "inbox", "*.md")).sort.map do |path|
        data, body = read_state_document(path)
        RetroState.validate_candidate(data, body, label: path, routed: true)
        [path, data]
      end
    end

    def archived_candidates
      Dir.glob(File.join(root, "retrospectives", "archive", "*.md")).sort.map do |path|
        data, body = read_state_document(path)
        RetroState.validate_candidate(data, body, label: path, routed: true, archived: true)
        [path, data]
      end
    end

    def accepted_records(include_body: false)
      Dir.glob(File.join(root, "retrospectives", "accepted", "*.md")).sort.map do |path|
        data, body = read_state_document(path)
        RetroState.validate_accepted(data, body, label: path, assigned: true)
        include_body ? [path, data, body] : [path, data]
      end
    end

    def learning_audits
      Dir.glob(File.join(root, "audits", "learning-process", "*.md")).sort.map do |path|
        data, body = read_state_document(path)
        RetroState.validate_learning_audit(data, body, label: path, assigned: true)
        [path, data]
      end
    end

    # Retain the original pathname so installed helper versions share one writer lock.
    def with_state_lock
      validate_state_path!(state_lock_path)
      File.open(state_lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        yield
      end
    end

    def operation_checkpoint(point)
      @fault_injector&.call(point)
    end

    def action_reference_open?(action_id)
      case action_id
      when /\ARC-/
        path = candidate_path("archive", action_id)
        return false unless File.file?(path)

        data, body = read_state_document(path)
        RetroState.validate_candidate(data, body, label: path, routed: true, archived: true)
        data.fetch("triage").fetch("verdict") == "defer"
      when /\ASD-/
        auxiliary_status_open?(File.join(root, "drafts", "#{action_id}.md"), :draft)
      when /\ALE-/
        auxiliary_status_open?(ledger_path(action_id), :ledger)
      else
        false
      end
    end

    def action_reference_exists?(action_id)
      case action_id
      when /\ARC-/
        File.file?(candidate_path("archive", action_id))
      when /\ASD-/
        File.file?(File.join(root, "drafts", "#{action_id}.md"))
      when /\ALE-/
        File.file?(ledger_path(action_id))
      else
        false
      end
    end

    def auxiliary_status_open?(path, type)
      return false unless File.file?(path)

      data, body = read_state_document(path)
      case type
      when :draft
        RetroState.validate_draft(data, body, label: path, assigned: true)
        %w[open revised].include?(data["status"])
      when :ledger
        RetroState.validate_ledger_entry(data, body, label: path, assigned: true)
        data["status"] == "open"
      end
    end

    def canonical_root(path)
      cursor = File.expand_path(path)
      suffix = []
      until File.exist?(cursor)
        raise Error, "state root contains a dangling symlink: #{path}" if File.symlink?(cursor)

        parent = File.dirname(cursor)
        break if parent == cursor

        suffix << File.basename(cursor)
        cursor = parent
      end
      File.join(File.realpath(cursor), *suffix.reverse)
    rescue Errno::ENOENT, Errno::EACCES => e
      raise Error, "could not resolve state root #{path}: #{e.message}"
    end

    def validate_papercut_reference!(closure)
      case closure["outcome"]
      when "duplicate"
        related_id = closure.fetch("related_papercut_id")
        exists = %w[inbox archive].any? { |area| File.file?(papercut_path(area, related_id)) }
        raise Error, "related papercut does not exist: #{related_id}" unless exists
      when "candidate"
        related_id = closure.fetch("related_candidate_id")
        exists = %w[inbox archive].any? { |area| File.file?(candidate_path(area, related_id)) }
        raise Error, "related candidate does not exist: #{related_id}" unless exists
      end
    end

    def validate_auxiliary_dir(errors, directory, id_field)
      ids = {}
      Dir.glob(File.join(root, directory, "*.md")).sort.each do |path|
        data, body = read_state_document(path)
        yield(data, body, path)
        id = data.fetch(id_field)
        errors << "#{path}: filename must be #{id}.md" unless File.basename(path) == "#{id}.md"
        if ids.key?(id)
          errors << "#{path}: duplicate #{id_field} also used by #{ids.fetch(id)}"
        else
          ids[id] = path
        end
      rescue Error => e
        errors << e.message
      end
    end

    def ensure_initialized
      raise Error, "state root is not initialized: #{root}" unless Dir.exist?(root)

      refuse_git_worktree!
      validate_state_layout!
      validate_version
      STATE_DIRS.each do |relative|
        path = File.join(root, relative)
        raise Error, "state directory is missing: #{path}" unless Dir.exist?(path)
      end
    end

    def verification_dirs_present?
      paths = VERIFICATION_DIRS.map { |relative| File.join(root, relative) }
      present = paths.map { |path| Dir.exist?(path) }
      return false if present.none?
      return true if present.all?

      missing = paths.zip(present).reject { |_path, exists| exists }.map(&:first)
      raise Error, "verification state directory is missing: #{missing.join(", ")}"
    end

    def ensure_verification_dirs
      validate_state_layout!
      VERIFICATION_DIRS.each do |relative|
        path = File.join(root, relative)
        FileUtils.mkdir_p(path, mode: 0o700)
        File.chmod(0o700, path)
      end
    end

    def validate_version
      path = File.join(root, "state-version")
      raise Error, "state-version is missing: #{path}" unless File.file?(path)
      validate_state_path!(path)
      return if File.read(path).strip == SCHEMA_VERSION.to_s

      raise Error, "unsupported state version in #{path}"
    end

    def refuse_git_worktree!
      cursor = root
      cursor = File.dirname(cursor) until File.exist?(cursor) || cursor == File.dirname(cursor)
      loop do
        marker = File.join(cursor, ".git")
        if File.file?(marker) || (File.directory?(marker) && File.file?(File.join(marker, "HEAD")))
          raise Error, "state root must not be inside a Git worktree: #{root}"
        end
        parent = File.dirname(cursor)
        break if parent == cursor

        cursor = parent
      end
    end

    def candidate_path(area, candidate_id)
      unless candidate_id.match?(/\ARC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "invalid candidate_id: #{candidate_id}"
      end

      File.join(root, "retrospectives", area, "#{candidate_id}.md")
    end

    def accepted_path(accepted_id)
      unless accepted_id.match?(/\ASCR-\d{8}-[a-f0-9]{6}\z/)
        raise Error, "invalid accepted_id: #{accepted_id}"
      end

      File.join(root, "retrospectives", "accepted", "#{accepted_id}.md")
    end

    def learning_audit_path(audit_id)
      unless audit_id.match?(/\ALA-\d{8}-[a-f0-9]{6}\z/)
        raise Error, "invalid audit_id: #{audit_id}"
      end

      File.join(root, "audits", "learning-process", "#{audit_id}.md")
    end

    def state_lock_path
      File.join(root, "audits", "learning-process", "artifact-cadence.lock")
    end

    def papercut_path(area, papercut_id)
      unless papercut_id.match?(/\APC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "invalid papercut_id: #{papercut_id}"
      end

      File.join(root, "papercuts", area, "#{papercut_id}.md")
    end

    def verification_path(area, proposal_id)
      unless proposal_id.match?(/\AVP-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "invalid verification_proposal_id: #{proposal_id}"
      end

      File.join(root, "verifications", area, "#{proposal_id}.md")
    end

    def ledger_path(ledger_id)
      unless ledger_id.match?(/\ALE-\d{8}-[a-f0-9]{6}\z/)
        raise Error, "invalid ledger_id: #{ledger_id}"
      end

      File.join(root, "ledgers", "#{ledger_id}.md")
    end

    def unique_papercut_id(prefix)
      100.times do
        id = "#{prefix}-#{SecureRandom.hex(3)}"
        paths = Dir.glob(File.join(root, "papercuts", "**", "#{id}.md"))
        return id if paths.empty?
      end
      raise Error, "could not allocate a unique papercut ID"
    end

    def unique_verification_id(prefix)
      100.times do
        id = "#{prefix}-#{SecureRandom.hex(3)}"
        paths = Dir.glob(File.join(root, "verifications", "**", "#{id}.md"))
        return id if paths.empty?
      end
      raise Error, "could not allocate a unique verification proposal ID"
    end

    def unique_id(prefix)
      100.times do
        id = "#{prefix}-#{SecureRandom.hex(3)}"
        paths = Dir.glob(File.join(root, "retrospectives", "**", "#{id}.md"))
        return id if paths.empty?
      end
      raise Error, "could not allocate a unique record ID"
    end

    def unique_auxiliary_id(prefix, directory)
      100.times do
        id = "#{prefix}-#{Time.now.utc.strftime("%Y%m%d")}-#{SecureRandom.hex(3)}"
        return id unless File.exist?(File.join(root, directory, "#{id}.md"))
      end
      raise Error, "could not allocate a unique #{prefix} ID"
    end

    def exclusive_write(path, content)
      with_prepared_file(path, content) { |temporary| File.link(temporary, path) }
    rescue Errno::EEXIST
      raise Error, "refusing to overwrite existing state file: #{path}"
    end

    def replace_write(path, content)
      with_prepared_file(path, content) { |temporary| File.rename(temporary, path) }
    end

    def with_prepared_file(path, content)
      validate_state_path!(path)
      temporary = "#{path}.tmp-#{Process.pid}-#{SecureRandom.hex(3)}"
      created = false
      File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        created = true
        file.write(content)
        file.flush
        file.fsync
      end
      operation_checkpoint(:state_file_prepared)
      yield temporary
    ensure
      File.unlink(temporary) if created && File.exist?(temporary)
    end
  end
end
