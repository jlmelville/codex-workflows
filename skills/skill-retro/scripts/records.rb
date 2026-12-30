# frozen_string_literal: true

# codex-workflows: internal-skill-script: Protocol vocabulary, validators and templates used by retro-state.rb.

module RetroState
  SCHEMA_VERSION = 1
  STATE_ENV = "CODEX_WORKFLOWS_STATE_DIR"
  VERDICTS = %w[accept defer reject split merge no-change local-fix external-owner].freeze
  DISPOSITIONS = %w[accepted implemented no-change superseded reverted].freeze
  VERIFICATIONS = %w[unverified supported contradicted].freeze
  VERIFICATION_BASES = %w[none later-session deterministic-test].freeze
  COMMIT_HASH_PATTERN = /\A[0-9a-f]{7,40}\z/
  VERIFICATION_PROPOSAL_STATES = %w[supported contradicted].freeze
  VERIFICATION_PROPOSAL_VERDICTS = %w[apply reject].freeze
  VERIFICATION_CLAIMS = %w[
    executable-correctness guidance-conformance intended-outcome comparative-improvement
  ].freeze
  TERMINAL_CONTRADICTION_DISPOSITIONS = %w[superseded reverted].freeze
  AUDIT_KINDS = %w[learning-process skill-repository].freeze
  ARTIFACT_AUDIT_ARCHIVE_THRESHOLD = 10
  CONFIDENCES = %w[high medium low].freeze
  EVIDENCE_LINEAGES = %w[independent descendant mixed unknown not-applicable].freeze
  RECOMMENDATIONS = %w[
    update-existing no-change new-skill new-script new-prompt uncertain
  ].freeze
  PAPERCUT_KINDS = %w[
    command tool-call documentation-or-link environment repository-convention
    validation-order tooling-version other
  ].freeze
  PAPERCUT_IMPACTS = %w[retry dead-end blocked noise ambiguity].freeze
  PAPERCUT_RESOLUTIONS = %w[worked-around resolved unresolved].freeze
  PAPERCUT_OWNERS = %w[
    unknown repo-local skill-system environment external-tool external-docs
  ].freeze
  PAPERCUT_CLASSIFICATIONS = {
    "kind" => PAPERCUT_KINDS,
    "impact" => PAPERCUT_IMPACTS,
    "resolution" => PAPERCUT_RESOLUTIONS,
    "owner_hint" => PAPERCUT_OWNERS
  }.freeze
  PAPERCUT_OUTCOMES = %w[
    no-action local-fix candidate external-owner duplicate
  ].freeze
  DRAFT_STATUSES = %w[open revised activated deprecated].freeze
  LEDGER_STATUSES = %w[open closed].freeze
  FOLLOW_UP_FIELDS = %w[owner review_trigger next_action close_condition].freeze
  DEFERRAL_FIELDS = ["unresolved_decision", *FOLLOW_UP_FIELDS].freeze
  STATE_DIRS = %w[
    retrospectives/inbox
    retrospectives/archive
    retrospectives/accepted
    papercuts/inbox
    papercuts/archive
    drafts
    ledgers
    audits/learning-process
  ].freeze
  VERIFICATION_DIRS = %w[
    verifications/inbox
    verifications/archive
  ].freeze
  FORBIDDEN_PATTERNS = [
    [%r{(?:^|/)\.codex/(?:sessions|history|logs|attachments)(?:/|\b)}, "raw Codex runtime history path"],
    [%r{(?:^|/)auth\.json\b}, "Codex auth file"],
    [%r{(?:^|/)sessions/[^[:space:]]+\.jsonl\b}, "raw session transcript path"],
    [%r{/(?:home|Users)/[^/[:space:]]+/}, "unredacted user-home path"],
    [%r{[A-Za-z]:\\Users\\[^\\[:space:]]+\\}, "unredacted Windows user-home path"],
    [/BEGIN (?:OPENSSH|RSA|DSA|EC|PGP) PRIVATE KEY/, "private key material"],
    [/(?:ghp|github_pat)_[A-Za-z0-9_]{20,}/, "GitHub token-shaped value"],
    [/\bsk-[A-Za-z0-9_-]{20,}\b/, "API key-shaped value"]
  ].freeze

  class Error < StandardError; end
  class MissingStateRoot < Error; end

  module_function

  def read_document(path)
    text = (path == "-") ? $stdin.read : File.read(path, encoding: "UTF-8")
    parse_document(text, label: (path == "-") ? "standard input" : path)
  end

  def parse_document(text, label: "document")
    parts = text.split(/^---\s*$/, 3)
    raise Error, "#{label}: missing YAML frontmatter" unless parts.length == 3

    data = YAML.safe_load(parts.fetch(1), permitted_classes: [Date], aliases: false)
    raise Error, "#{label}: YAML frontmatter must be a mapping" unless data.is_a?(Hash)

    [stringify_keys(data), parts.fetch(2).sub(/\A\r?\n/, "")]
  rescue Psych::Exception => e
    raise Error, "#{label}: invalid YAML frontmatter: #{e.message}"
  end

  def stringify_keys(value)
    case value
    when Hash
      value.to_h { |key, item| [key.to_s, stringify_keys(item)] }
    when Array
      value.map { |item| stringify_keys(item) }
    else
      value
    end
  end

  def render_document(data, body)
    yaml = YAML.dump(data).sub(/\A---\s*\n/, "")
    "---\n#{yaml}---\n\n#{body.rstrip}\n"
  end

  def blank?(value)
    value.nil? || (value.respond_to?(:empty?) && value.empty?)
  end

  def without_keys(data, *keys)
    data.dup.tap do |copy|
      keys.each { |key| copy.delete(key) }
    end
  end

  def require_fields(data, fields, label)
    fields.each do |field|
      value = data[field]
      unless value.is_a?(String) && !value.empty?
        raise Error, "#{label}: #{field} must be a non-empty string"
      end
    end
  end

  def require_string_array(data, field, label, allow_empty: false)
    value = data[field]
    valid = value.is_a?(Array) && (allow_empty || !value.empty?) &&
      value.all? { |item| item.is_a?(String) && !item.empty? }
    return if valid

    qualifier = allow_empty ? "an array of strings" : "a non-empty array of strings"
    raise Error, "#{label}: #{field} must be #{qualifier}"
  end

  def validate_common(data, text, label)
    unless data["schema_version"] == SCHEMA_VERSION
      raise Error, "#{label}: schema_version must be #{SCHEMA_VERSION}"
    end

    FORBIDDEN_PATTERNS.each do |pattern, description|
      raise Error, "#{label}: contains forbidden #{description}" if text.match?(pattern)
    end
  end

  def validate_candidate(data, body, label:, routed:, archived: false)
    text = render_document(data, body)
    validate_common(data, text, label)
    unless %w[candidate observation].include?(data["record_type"])
      raise Error, "#{label}: record_type must be observation or legacy candidate"
    end

    require_fields(data, %w[title source_scope observation redaction_review], label)
    require_string_array(data, "decisive_evidence", label)
    if data["record_type"] == "candidate"
      require_fields(data, %w[
        reusable_lesson existing_coverage missing_delta proposed_destination smallest_change
        test_status confidence recommendation
      ], label)
      lineage_present = data.key?("evidence_lineage") || data.key?("evidence_lineage_note")
      if !routed || lineage_present
        require_fields(data, %w[evidence_lineage evidence_lineage_note], label)
        validate_enum(data, "evidence_lineage", EVIDENCE_LINEAGES, label)
      end
      validate_enum(data, "confidence", CONFIDENCES, label)
      validate_enum(data, "recommendation", RECOMMENDATIONS, label)
    end

    validate_supersession(data, label)

    if routed
      require_fields(data, %w[candidate_id created_at intake_digest], label)
      unless data["candidate_id"].match?(/\ARC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid candidate_id"
      end
      unless data["created_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{label}: created_at must be a UTC timestamp"
      end
      unless data["intake_digest"].match?(/\A[a-f0-9]{64}\z/)
        raise Error, "#{label}: intake_digest must be a SHA-256 digest"
      end
      intake = without_keys(data, "intake_digest", "triage", "triage_history")
      expected_digest = Digest::SHA256.hexdigest(render_document(intake, body))
      unless data["intake_digest"] == expected_digest
        raise Error, "#{label}: intake fields changed after routing"
      end
    elsif data.key?("candidate_id") || data.key?("created_at") || data.key?("intake_digest")
      raise Error, "#{label}: unrouted input must not assign identity fields"
    end

    triage = data["triage"]
    triage_history = data.fetch("triage_history", [])
    if archived
      validate_triage(triage, data["candidate_id"], label)
      if data["record_type"] == "observation" && %w[accept split].include?(triage["verdict"])
        require_fields(triage, %w[evidence_lineage evidence_lineage_note], label)
        validate_enum(triage, "evidence_lineage", EVIDENCE_LINEAGES, label)
      end
      if data["supersedes_accepted_id"] && triage["supersedes_accepted_id"] &&
          data["supersedes_accepted_id"] != triage["supersedes_accepted_id"]
        raise Error, "#{label}: review cannot replace original supersession evidence"
      end
      unless triage_history.is_a?(Array)
        raise Error, "#{label}: triage_history must be an array"
      end
      triage_history.each_with_index do |prior_triage, index|
        history_label = "#{label} triage_history[#{index}]"
        validate_triage(prior_triage, data["candidate_id"], history_label)
        unless prior_triage["verdict"] == "defer"
          raise Error, "#{history_label}: prior verdict must be defer"
        end
      end
      reviewed_at = triage_history.map { |item| item.fetch("reviewed_at") }
      reviewed_at << triage.fetch("reviewed_at")
      unless reviewed_at.each_cons(2).all? { |earlier, later| earlier < later }
        raise Error, "#{label}: triage decisions must have increasing reviewed_at timestamps"
      end
    elsif triage || data.key?("triage_history")
      raise Error, "#{label}: inbox candidate must not contain triage data"
    end
  end

  def validate_supersession(data, label)
    supersedes_id = data["supersedes_accepted_id"]
    now_false = data["now_false"]
    if supersedes_id || now_false
      require_fields(data, %w[supersedes_accepted_id now_false], label)
      unless supersedes_id.match?(/\ASCR-\d{8}-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid supersedes_accepted_id"
      end
    end
  end

  def validate_verification_proposal(data, body, label:, routed:, archived: false)
    text = render_document(data, body)
    validate_common(data, text, label)
    unless data["record_type"] == "verification-proposal"
      raise Error, "#{label}: record_type must be verification-proposal"
    end

    require_fields(
      data,
      %w[
        title source_scope target_accepted_id proposed_verification
        verification_basis opportunity_match claim observation redaction_review
      ],
      label
    )
    require_string_array(data, "decisive_evidence", label)
    unless data["target_accepted_id"].match?(/\ASCR-\d{8}-[a-f0-9]{6}\z/)
      raise Error, "#{label}: invalid target_accepted_id"
    end
    validate_enum(data, "proposed_verification", VERIFICATION_PROPOSAL_STATES, label)
    unless %w[later-session deterministic-test].include?(data["verification_basis"])
      raise Error, "#{label}: verification_basis must be later-session or deterministic-test"
    end
    validate_enum(data, "claim", VERIFICATION_CLAIMS, label)
    if data.key?("source_observation_ids")
      require_string_array(data, "source_observation_ids", label)
      unless data["source_observation_ids"].all? { |id| id.match?(/\A(?:RC|PC)-\d{8}T\d{6}Z-[a-f0-9]{6}\z/) }
        raise Error, "#{label}: invalid source_observation_ids"
      end
    end
    if data.key?("review")
      review = data["review"]
      raise Error, "#{label}: review must be a mapping" unless review.is_a?(Hash)
      unless (review.keys - %w[verification_proposal_id verdict rationale reviewed_at close_observation_ids]).empty?
        raise Error, "#{label}: unexpected reviewed-submission field"
      end
      validate_verification_decision(review.merge("schema_version" => SCHEMA_VERSION,
        "record_type" => "verification-decision"), "", label: label,
        expected_id: data["verification_proposal_id"])
      raise Error, "#{label}: reviewed submissions must apply" unless review["verdict"] == "apply"
      require_string_array(review, "close_observation_ids", label, allow_empty: true)
      ids = review.fetch("close_observation_ids")
      unless ids.uniq == ids && ids.all? { |id| id.match?(/\ARC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/) } &&
          (ids - data.fetch("source_observation_ids", [])).empty?
        raise Error, "#{label}: close_observation_ids must select distinct RC source observations"
      end
    end
    if data["proposed_verification"] == "contradicted"
      require_fields(data, %w[what_is_false], label)
    elsif data.key?("what_is_false")
      raise Error, "#{label}: supported proposals must not contain what_is_false"
    end
    if data.key?("supplemental_reason")
      require_fields(data, %w[supplemental_reason], label)
      unless data["proposed_verification"] == "supported"
        raise Error, "#{label}: supplemental_reason is only for supported proposals"
      end
    end

    if routed
      require_fields(data, %w[verification_proposal_id created_at intake_digest], label)
      unless data["verification_proposal_id"].match?(/\AVP-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid verification_proposal_id"
      end
      unless data["created_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{label}: created_at must be a UTC timestamp"
      end
      unless data["intake_digest"].match?(/\A[a-f0-9]{64}\z/)
        raise Error, "#{label}: intake_digest must be a SHA-256 digest"
      end
      intake = without_keys(data, "intake_digest", "triage")
      expected_digest = Digest::SHA256.hexdigest(render_document(intake, body))
      unless data["intake_digest"] == expected_digest
        raise Error, "#{label}: verification proposal intake fields changed after routing"
      end
    elsif %w[verification_proposal_id created_at intake_digest].any? { |field| data.key?(field) }
      raise Error, "#{label}: unrouted verification proposal must not assign identity fields"
    end

    triage = data["triage"]
    if archived
      validate_verification_triage(triage, data["verification_proposal_id"], label)
      if data.key?("review")
        if triage["verdict"] == "reject"
          unless triage.keys.sort == data["review"].keys.sort && triage["close_observation_ids"] == []
            raise Error, "#{label}: rejected reviewed submission cannot close observations"
          end
        elsif without_keys(triage, "acknowledged_closures") != data["review"]
          raise Error, "#{label}: archived decision differs from the reviewed submission"
        end
        if triage.key?("acknowledged_closures")
          acknowledgments = triage["acknowledged_closures"]
          unless acknowledgments.is_a?(Hash) && acknowledgments.any? &&
              (acknowledgments.keys - data["review"]["close_observation_ids"]).empty?
            raise Error, "#{label}: acknowledgments must select planned observation closures"
          end
          acknowledgments.each_value do |ack|
            raise Error, "#{label}: acknowledgment must be a mapping" unless ack.is_a?(Hash)
            require_fields(ack, %w[rationale reviewed_at record_digest], label)
            unless ack.keys.sort == %w[rationale record_digest reviewed_at] &&
                ack["reviewed_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/) &&
                ack["record_digest"].match?(/\A[a-f0-9]{64}\z/)
              raise Error, "#{label}: invalid closure acknowledgment"
            end
          end
        end
      end
    elsif triage
      raise Error, "#{label}: inbox verification proposal must not contain triage data"
    end
  end

  def validate_verification_triage(triage, proposal_id, label)
    raise Error, "#{label}: missing triage mapping" unless triage.is_a?(Hash)

    require_fields(
      triage,
      %w[verification_proposal_id verdict rationale reviewed_at],
      "#{label} triage"
    )
    unless triage["verification_proposal_id"] == proposal_id
      raise Error, "#{label}: triage verification_proposal_id does not match intake"
    end
    validate_enum(triage, "verdict", VERIFICATION_PROPOSAL_VERDICTS, "#{label} triage")
    unless triage["reviewed_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
      raise Error, "#{label}: triage reviewed_at must be a UTC timestamp"
    end
  end

  def validate_verification_decision(data, body, label:, expected_id: nil)
    text = render_document(data, body)
    validate_common(data, text, label)
    unless data["record_type"] == "verification-decision"
      raise Error, "#{label}: record_type must be verification-decision"
    end

    require_fields(
      data,
      %w[verification_proposal_id verdict rationale reviewed_at],
      label
    )
    proposal_id = data["verification_proposal_id"]
    unless proposal_id.match?(/\AVP-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
      raise Error, "#{label}: invalid verification_proposal_id"
    end
    if expected_id && proposal_id != expected_id
      raise Error, "#{label}: verification_proposal_id does not match #{expected_id}"
    end
    validate_enum(data, "verdict", VERIFICATION_PROPOSAL_VERDICTS, label)
    unless data["reviewed_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
      raise Error, "#{label}: reviewed_at must be a UTC timestamp"
    end
  end

  def validate_papercut(data, body, label:, routed:, archived: false)
    text = render_document(data, body)
    validate_common(data, text, label)
    unless data["record_type"] == "papercut"
      raise Error, "#{label}: record_type must be papercut"
    end

    require_fields(
      data,
      %w[
        source_scope kind observation impact resolution owner_hint
        redaction_review
      ],
      label
    )
    if data.key?("workaround") && (!data["workaround"].is_a?(String) || data["workaround"].empty?)
      raise Error, "#{label}: workaround must be a non-empty string when present"
    end

    if routed
      require_fields(data, %w[papercut_id created_at intake_digest], label)
      unless data["papercut_id"].match?(/\APC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid papercut_id"
      end
      unless data["created_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{label}: created_at must be a UTC timestamp"
      end
      unless data["intake_digest"].match?(/\A[a-f0-9]{64}\z/)
        raise Error, "#{label}: intake_digest must be a SHA-256 digest"
      end
      intake = without_keys(data, "intake_digest", "closure")
      expected_digest = Digest::SHA256.hexdigest(render_document(intake, body))
      unless data["intake_digest"] == expected_digest
        raise Error, "#{label}: papercut intake fields changed after recording"
      end
      validate_papercut_schema_repairs(data, body, label)
    elsif data.key?("papercut_id") || data.key?("created_at") || data.key?("intake_digest")
      raise Error, "#{label}: unrecorded papercut must not assign identity fields"
    elsif data.key?("schema_repairs")
      raise Error, "#{label}: unrecorded papercut must not contain schema repair history"
    end

    closure = data["closure"]
    if archived
      validate_papercut_closure(closure, data["papercut_id"], label)
    elsif closure
      raise Error, "#{label}: open papercut must not contain closure data"
    end
    unless routed
      PAPERCUT_CLASSIFICATIONS.each do |field, allowed|
        validate_enum(data, field, allowed, label)
      end
    end
  end

  def validate_papercut_schema_repairs(data, body, label)
    repairs = data["schema_repairs"]
    return unless repairs
    unless repairs.is_a?(Array) && !repairs.empty? && repairs.all? { |repair| repair.is_a?(Hash) }
      raise Error, "#{label}: schema_repairs must be a non-empty array of mappings"
    end

    working = without_keys(data, "intake_digest", "closure")
    repairs.length.downto(1) do |length|
      repair = repairs.fetch(length - 1)
      repair_label = "#{label} schema repair #{length}"
      allowed_fields = %w[
        repaired_at rationale redaction_review prior_intake_digest
        replaced_intake_digest digest_recovery authenticated_classifications changes
      ]
      unexpected = repair.keys - allowed_fields
      unless unexpected.empty?
        raise Error, "#{repair_label}: unexpected field: #{unexpected.first}"
      end
      require_fields(
        repair,
        %w[
          repaired_at rationale redaction_review prior_intake_digest
          replaced_intake_digest digest_recovery
        ],
        repair_label
      )
      unless repair["repaired_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{repair_label}: repaired_at must be a UTC timestamp"
      end
      unless repair["prior_intake_digest"].match?(/\A[a-f0-9]{64}\z/)
        raise Error, "#{repair_label}: prior_intake_digest must be a SHA-256 digest"
      end
      unless repair["replaced_intake_digest"].match?(/\A[a-f0-9]{64}\z/)
        raise Error, "#{repair_label}: replaced_intake_digest must be a SHA-256 digest"
      end
      digest_recovery = repair["digest_recovery"]
      unless %w[matched classification-only current-evidence-authorized].include?(digest_recovery)
        raise Error, "#{repair_label}: invalid digest_recovery"
      end

      authenticated = repair["authenticated_classifications"]
      if authenticated
        unless authenticated.is_a?(Hash) && authenticated.keys.sort == PAPERCUT_CLASSIFICATIONS.keys.sort
          raise Error, "#{repair_label}: authenticated_classifications must contain the complete tuple"
        end
        authenticated.each do |field, value|
          unless PAPERCUT_CLASSIFICATIONS.fetch(field).include?(value)
            raise Error, "#{repair_label}: authenticated #{field} is not valid"
          end
        end
      end

      changes = repair["changes"]
      unless changes.is_a?(Hash) && !changes.empty?
        raise Error, "#{repair_label}: changes must be a non-empty mapping"
      end
      unexpected_changes = changes.keys - PAPERCUT_CLASSIFICATIONS.keys
      unless unexpected_changes.empty?
        raise Error, "#{repair_label}: unsupported repaired field: #{unexpected_changes.first}"
      end
      changes.each do |field, change|
        unless change.is_a?(Hash) && change.keys.sort == %w[from to]
          raise Error, "#{repair_label}: #{field} change must contain only from and to"
        end
        require_fields(change, %w[from to], "#{repair_label} #{field}")
        if change["from"] == change["to"]
          raise Error, "#{repair_label}: #{field} change must alter the value"
        end
        if PAPERCUT_CLASSIFICATIONS.fetch(field).include?(change["from"])
          unless authenticated && change["to"] == authenticated[field]
            raise Error, "#{repair_label}: #{field} repair changed an already-valid value"
          end
        end
        unless PAPERCUT_CLASSIFICATIONS.fetch(field).include?(change["to"])
          raise Error, "#{repair_label}: #{field} repair target is not valid"
        end
        unless working[field] == change["to"]
          raise Error, "#{repair_label}: #{field} repair does not match current state"
        end
      end

      prior_repairs = repairs.first(length - 1)
      if prior_repairs.empty?
        working.delete("schema_repairs")
      else
        working["schema_repairs"] = prior_repairs
      end
      changes.each { |field, change| working[field] = change.fetch("from") }
      replaced_digest = Digest::SHA256.hexdigest(render_document(working, body))
      unless repair["replaced_intake_digest"] == replaced_digest
        raise Error, "#{repair_label}: replaced_intake_digest does not match repair history"
      end
      prior_state = authenticated ? working.merge(authenticated) : working
      prior_digest = Digest::SHA256.hexdigest(render_document(prior_state, body))
      case digest_recovery
      when "matched"
        if authenticated || repair["prior_intake_digest"] != prior_digest || prior_digest != replaced_digest
          raise Error, "#{repair_label}: matched digest recovery is inconsistent"
        end
      when "classification-only"
        raise Error, "#{repair_label}: classification-only digest recovery is inconsistent" unless authenticated
        unless repair["prior_intake_digest"] == prior_digest
          raise Error, "#{repair_label}: prior_intake_digest does not match repair history"
        end
      when "current-evidence-authorized"
        if authenticated || repair["prior_intake_digest"] == replaced_digest
          raise Error, "#{repair_label}: current-evidence digest recovery is inconsistent"
        end
      end
      unless digest_recovery == "current-evidence-authorized" || repair["prior_intake_digest"] == prior_digest
        raise Error, "#{repair_label}: prior_intake_digest does not match repair history"
      end
      working = prior_state
    end
  end

  def validate_papercut_closure(closure, papercut_id, label)
    raise Error, "#{label}: missing closure mapping" unless closure.is_a?(Hash)

    require_fields(closure, %w[outcome rationale closed_at], "#{label} closure")
    validate_enum(closure, "outcome", PAPERCUT_OUTCOMES, "#{label} closure")
    unless closure["closed_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
      raise Error, "#{label}: closure closed_at must be a UTC timestamp"
    end

    related_papercut_id = closure["related_papercut_id"]
    related_candidate_id = closure["related_candidate_id"]
    case closure["outcome"]
    when "duplicate"
      require_fields(closure, %w[related_papercut_id], "#{label} duplicate closure")
      unless related_papercut_id.match?(/\APC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid related_papercut_id"
      end
      if related_papercut_id == papercut_id
        raise Error, "#{label}: duplicate papercut cannot reference itself"
      end
      if related_candidate_id
        raise Error, "#{label}: duplicate closure must not contain related_candidate_id"
      end
    when "candidate"
      require_fields(closure, %w[related_candidate_id], "#{label} candidate closure")
      unless related_candidate_id.match?(/\ARC-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid related_candidate_id"
      end
      if related_papercut_id
        raise Error, "#{label}: candidate closure must not contain related_papercut_id"
      end
    else
      if related_papercut_id || related_candidate_id
        raise Error, "#{label}: #{closure["outcome"]} closure must not contain a related ID"
      end
    end
  end

  def validate_enum(data, field, allowed, label)
    return if allowed.include?(data[field])

    raise Error, "#{label}: #{field} must be one of #{allowed.join(", ")}"
  end

  def validate_follow_up(data, label, legacy_allowed:)
    fields = FOLLOW_UP_FIELDS
    fields -= %w[owner] if legacy_allowed && !data.key?("owner")
    require_fields(data, fields, label)
  end

  def validate_triage(triage, candidate_id, label)
    raise Error, "#{label}: missing triage mapping" unless triage.is_a?(Hash)

    require_fields(triage, %w[candidate_id verdict rationale reviewed_at], "#{label} triage")
    unless triage["candidate_id"] == candidate_id
      raise Error, "#{label}: triage candidate_id does not match intake"
    end
    unless VERDICTS.include?(triage["verdict"])
      raise Error, "#{label}: verdict must be one of #{VERDICTS.join(", ")}"
    end

    validate_supersession(triage, "#{label} triage")
    related = triage.fetch("related_candidate_ids", [])
    unless related.is_a?(Array) && related.all? { |item| item.is_a?(String) && !item.empty? }
      raise Error, "#{label}: related_candidate_ids must be an array of strings"
    end

    return unless triage["verdict"] == "defer"

    require_fields(triage, %w[unresolved_decision], "#{label} deferred triage") if
      triage.key?("owner") || triage.key?("review_trigger_contract_version")
    validate_follow_up(triage, "#{label} deferred triage", legacy_allowed: true)
  end

  def validate_decision(data, body, label:, expected_id: nil)
    text = render_document(data, body)
    validate_common(data, text, label)
    raise Error, "#{label}: record_type must be decision" unless data["record_type"] == "decision"

    require_fields(data, %w[candidate_id verdict rationale reviewed_at], label)
    unless data["reviewed_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
      raise Error, "#{label}: reviewed_at must be a UTC timestamp"
    end
    if expected_id && data["candidate_id"] != expected_id
      raise Error, "#{label}: candidate_id does not match #{expected_id}"
    end
    unless VERDICTS.include?(data["verdict"])
      raise Error, "#{label}: verdict must be one of #{VERDICTS.join(", ")}"
    end
    validate_supersession(data, label)
    require_string_array(data, "related_candidate_ids", label, allow_empty: true)
    if data["verdict"] == "defer"
      require_fields(data, %w[unresolved_decision], label)
      validate_follow_up(data, label, legacy_allowed: false)
    else
      trigger_fields = data.keys.select do |field|
        DEFERRAL_FIELDS.include?(field) || field.start_with?("review_trigger_")
      end
      unless trigger_fields.empty?
        raise Error, "#{label}: #{trigger_fields.first} is only valid for defer"
      end
    end
  end

  def validate_accepted(data, body, label:, assigned:, strict_contradiction: false)
    text = render_document(data, body)
    validate_common(data, text, label)
    raise Error, "#{label}: record_type must be accepted" unless data["record_type"] == "accepted"

    require_fields(
      data,
      %w[
        source_report_summary expected_behavior observed_behavior trigger
        non_trigger destination verification_opportunity redaction_review
        disposition verification verification_basis
      ],
      label
    )
    require_string_array(data, "originating_candidate_ids", label)
    require_string_array(data, "decisive_evidence", label)
    require_string_array(data, "implementation_commits", label, allow_empty: true)
    if data.key?("unverified_claims")
      require_string_array(data, "unverified_claims", label, allow_empty: true)
      claims = data.fetch("unverified_claims")
      if claims.any? { |claim| claim.strip.empty? } || claims.uniq.length != claims.length
        raise Error, "#{label}: unverified_claims must contain distinct, nonblank strings"
      end
    end
    if data.key?("applied_verification_proposal_ids")
      require_string_array(data, "applied_verification_proposal_ids", label)
      proposal_ids = data["applied_verification_proposal_ids"]
      unless proposal_ids.uniq.length == proposal_ids.length
        raise Error, "#{label}: applied_verification_proposal_ids must not contain duplicates"
      end
      proposal_ids.each do |proposal_id|
        unless proposal_id.match?(/\AVP-\d{8}T\d{6}Z-[a-f0-9]{6}\z/)
          raise Error, "#{label}: invalid applied_verification_proposal_ids entry"
        end
      end
    end
    if data.key?("supersedes_accepted_ids")
      require_string_array(data, "supersedes_accepted_ids", label)
      data["supersedes_accepted_ids"].each do |accepted_id|
        unless accepted_id.match?(/\ASCR-\d{8}-[a-f0-9]{6}\z/)
          raise Error, "#{label}: invalid supersedes_accepted_ids entry"
        end
      end
    end

    if assigned
      require_fields(data, %w[accepted_id accepted_at], label)
      unless data["accepted_id"].match?(/\ASCR-\d{8}-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid accepted_id"
      end
      unless data["accepted_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{label}: accepted_at must be a UTC timestamp"
      end
    elsif data.key?("accepted_id") || data.key?("accepted_at")
      raise Error, "#{label}: unrecorded accepted input must not assign identity fields"
    end

    unless DISPOSITIONS.include?(data["disposition"])
      raise Error, "#{label}: invalid disposition"
    end
    unless VERIFICATIONS.include?(data["verification"])
      raise Error, "#{label}: invalid verification"
    end
    unless VERIFICATION_BASES.include?(data["verification_basis"])
      raise Error, "#{label}: invalid verification_basis"
    end
    if data["verification"] == "unverified" && data["verification_basis"] != "none"
      raise Error, "#{label}: unverified records must use verification_basis: none"
    end
    if %w[supported contradicted].include?(data["verification"]) && data["verification_basis"] == "none"
      raise Error, "#{label}: supported or contradicted records need an evidence basis"
    end
    contradiction = data["contradiction"]
    if contradiction
      unless data["verification"] == "contradicted"
        raise Error, "#{label}: contradiction details require verification: contradicted"
      end
      validate_contradiction(contradiction, label)
    elsif data["verification"] == "contradicted" && strict_contradiction
      raise Error, "#{label}: newly contradicted records need contradiction details"
    end
    unless data["implementation_commits"].all? { |item| item.match?(COMMIT_HASH_PATTERN) }
      raise Error, "#{label}: implementation_commits must contain Git commit hashes"
    end
  end

  def validate_contradiction(contradiction, label)
    unless contradiction.is_a?(Hash)
      raise Error, "#{label}: contradiction must be a mapping"
    end

    require_fields(
      contradiction,
      %w[summary what_is_false recorded_at],
      "#{label} contradiction"
    )
    require_string_array(contradiction, "decisive_evidence", "#{label} contradiction")
    unless contradiction["recorded_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
      raise Error, "#{label}: contradiction recorded_at must be a UTC timestamp"
    end
    if contradiction.key?("resolution")
      resolution = contradiction["resolution"]
      unless resolution.is_a?(Hash)
        raise Error, "#{label}: contradiction resolution must be a mapping"
      end
      require_fields(resolution, %w[outcome rationale resolved_at], "#{label} contradiction resolution")
      unless resolution["outcome"] == "retained"
        raise Error, "#{label}: contradiction resolution outcome must be retained"
      end
      unless resolution["resolved_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{label}: contradiction resolution resolved_at must be a UTC timestamp"
      end
      if resolution["resolved_at"] < contradiction["recorded_at"]
        raise Error, "#{label}: contradiction resolution must not predate the contradiction"
      end
    end
    residual_id = contradiction["residual_ledger_id"]
    return unless residual_id
    return if residual_id.match?(/\ALE-\d{8}-[a-f0-9]{6}\z/)

    raise Error, "#{label}: invalid contradiction residual_ledger_id"
  end

  def contradiction_resolved?(accepted)
    TERMINAL_CONTRADICTION_DISPOSITIONS.include?(accepted["disposition"]) ||
      accepted.dig("contradiction", "resolution", "outcome") == "retained"
  end

  def validate_accepted_transition(current, replacement, label)
    unless replacement["originating_candidate_ids"] == current["originating_candidate_ids"]
      raise Error, "accepted record originating_candidate_ids must not change: #{label}"
    end
    unless replacement.fetch("supersedes_accepted_ids", []) == current.fetch("supersedes_accepted_ids", [])
      raise Error, "accepted record supersedes_accepted_ids must not change: #{label}"
    end
    missing_proposal_ids = current.fetch("applied_verification_proposal_ids", []) -
      replacement.fetch("applied_verification_proposal_ids", [])
    unless missing_proposal_ids.empty?
      raise Error, "accepted record applied_verification_proposal_ids must be preserved: #{label}"
    end
    return unless current["verification"] == "contradicted"

    unless replacement["verification"] == "contradicted"
      raise Error, "contradicted verification must be preserved: #{label}"
    end
    current_contradiction = current["contradiction"]
    return unless current_contradiction

    replacement_contradiction = replacement.fetch("contradiction")
    %w[summary what_is_false recorded_at].each do |field|
      next if replacement_contradiction[field] == current_contradiction[field]

      raise Error, "contradiction #{field} must be preserved: #{label}"
    end
    missing_evidence = current_contradiction.fetch("decisive_evidence") -
      replacement_contradiction.fetch("decisive_evidence")
    return if missing_evidence.empty?

    raise Error, "contradiction decisive_evidence must be preserved: #{label}"
  end

  def validate_draft(data, body, label:, assigned:)
    text = render_document(data, body)
    validate_common(data, text, label)
    raise Error, "#{label}: record_type must be draft" unless data["record_type"] == "draft"

    require_fields(data, %w[title purpose trigger_boundary status redaction_review], label)
    %w[evidence seeded_conventions missing_evidence activation_criteria].each do |field|
      require_string_array(data, field, label)
    end
    unless DRAFT_STATUSES.include?(data["status"])
      raise Error, "#{label}: status must be one of #{DRAFT_STATUSES.join(", ")}"
    end
    if %w[open revised].include?(data["status"])
      validate_follow_up(data, label, legacy_allowed: assigned)
    elsif data.key?("review_trigger_contract_version")
      validate_follow_up(data, label, legacy_allowed: assigned)
    end

    validate_assigned_id(data, label, assigned, "draft_id", /\ASD-\d{8}-[a-f0-9]{6}\z/)
  end

  def validate_ledger_entry(data, body, label:, assigned:)
    text = render_document(data, body)
    validate_common(data, text, label)
    unless data["record_type"] == "ledger-entry"
      raise Error, "#{label}: record_type must be ledger-entry"
    end

    require_fields(data, %w[title owner status last_reviewed redaction_review], label)
    require_string_array(data, "evidence", label)
    unless LEDGER_STATUSES.include?(data["status"])
      raise Error, "#{label}: status must be one of #{LEDGER_STATUSES.join(", ")}"
    end
    if data["status"] == "open"
      validate_follow_up(data, label, legacy_allowed: assigned)
    elsif data.key?("review_trigger_contract_version")
      validate_follow_up(data, label, legacy_allowed: assigned)
    end

    closure = data["closure"]
    if data["status"] == "open" && closure
      raise Error, "#{label}: open ledger must not contain closure data"
    elsif closure
      validate_ledger_closure(closure, label)
    end

    validate_assigned_id(data, label, assigned, "ledger_id", /\ALE-\d{8}-[a-f0-9]{6}\z/)
  end

  def validate_ledger_closure(closure, label)
    raise Error, "#{label}: ledger closure must be a mapping" unless closure.is_a?(Hash)

    require_fields(closure, %w[rationale closed_at], "#{label} closure")
    unless closure["closed_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
      raise Error, "#{label}: closure closed_at must be a UTC timestamp"
    end
  end

  def validate_learning_audit(data, body, label:, assigned:)
    text = render_document(data, body)
    validate_common(data, text, label)
    unless data["record_type"] == "learning-audit"
      raise Error, "#{label}: record_type must be learning-audit"
    end

    require_fields(data, %w[audit_kind summary redaction_review], label)
    require_string_array(data, "findings", label)
    require_string_array(data, "unresolved_action_ids", label, allow_empty: true)
    raise Error, "#{label}: audit diagnosis body must not be empty" if body.strip.empty?
    validate_enum(data, "audit_kind", AUDIT_KINDS, label)
    data["unresolved_action_ids"].each do |action_id|
      next if action_id.match?(/\A(?:RC-\d{8}T\d{6}Z|SD-\d{8}|LE-\d{8})-[a-f0-9]{6}\z/)

      raise Error, "#{label}: invalid unresolved_action_ids entry"
    end

    if assigned
      require_fields(data, %w[audit_id completed_at], label)
      if data.key?("candidate_archive_count") &&
          (!data["candidate_archive_count"].is_a?(Integer) || data["candidate_archive_count"].negative?)
        raise Error, "#{label}: candidate_archive_count must be a non-negative integer"
      end
      if data.key?("candidate_archives_total") &&
          (!data["candidate_archives_total"].is_a?(Integer) || data["candidate_archives_total"].negative?)
        raise Error, "#{label}: candidate_archives_total must be a non-negative integer"
      end
      unless data["audit_id"].match?(/\ALA-\d{8}-[a-f0-9]{6}\z/)
        raise Error, "#{label}: invalid audit_id"
      end
      unless data["completed_at"].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{label}: completed_at must be a UTC timestamp"
      end
    elsif %w[audit_id completed_at candidate_archive_count candidate_archives_total].any? { |field| data.key?(field) }
      raise Error, "#{label}: unrecorded audit input must not assign identity fields"
    end
  end

  def validate_assigned_id(data, label, assigned, field, pattern)
    timestamp_field = "created_at"
    if assigned
      require_fields(data, [field, timestamp_field], label)
      raise Error, "#{label}: invalid #{field}" unless data[field].match?(pattern)
      unless data[timestamp_field].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
        raise Error, "#{label}: #{timestamp_field} must be a UTC timestamp"
      end
    elsif data.key?(field) || data.key?(timestamp_field)
      raise Error, "#{label}: unrecorded input must not assign identity fields"
    end
  end

  def observation_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: observation
      title: "Short observation title"
      source_scope: "Sanitized task category; omit private names."
      observation: "What happened and why it may be worth improving."
      decisive_evidence:
        - "Bounded observed behavior, error, artifact or user feedback."
      redaction_review: "Confirmed no transcript, secret, private source or unredacted local path."
      ---

      Optional context: guidance in use, impact, workaround, outcome, or a clearly labeled hypothesis.
      Preserve useful facts already known; no remedy, owner or skill classification is required.
    MARKDOWN
  end

  def candidate_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: candidate
      title: "Short candidate title"
      source_scope: "Sanitized repository or task category; omit private names."
      evidence_lineage: unknown # #{EVIDENCE_LINEAGES.join(", ")}
      evidence_lineage_note: "Whether affected destination guidance was active and how it may have shaped what was attempted, noticed, or reported."
      observation: "What happened and why it matters."
      decisive_evidence:
        - "Bounded, sanitized failure signal or observed behavior."
      reusable_lesson: "What a fresh agent should reuse."
      existing_coverage: "Existing skill/reference coverage, or none."
      missing_delta: "The exact gap not already covered."
      proposed_destination: "Smallest natural skill, reference, script, prompt, or no change."
      smallest_change: "Minimum useful change; explain what a helper can enforce, what judgment remains, and why prose is needed when chosen. Both may apply."
      test_status: "What was exercised, or explicitly untested."
      confidence: medium
      recommendation: uncertain # #{RECOMMENDATIONS.join(", ")}
      redaction_review: "Confirmed no raw transcript, secret, private source, or unredacted local path is included."
      # For a decision-changing correction, also add:
      # supersedes_accepted_id: SCR-YYYYMMDD-abcdef
      # now_false: "What the earlier accepted outcome asserted that is now false."
      ---

      # Short candidate title

      Optional concise context. Keep this document self-contained and sanitized.
    MARKDOWN
  end

  def verification_proposal_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: verification-proposal
      title: "Short verification proposal title"
      source_scope: "Sanitized repository or task category; omit private names."
      target_accepted_id: SCR-YYYYMMDD-abcdef
      proposed_verification: supported # #{VERIFICATION_PROPOSAL_STATES.join(", ")}
      verification_basis: later-session # later-session, deterministic-test
      opportunity_match: "How this evidence exercises the target's exact recorded verification opportunity."
      claim: guidance-conformance # #{VERIFICATION_CLAIMS.join(", ")}
      observation: "What the later session or deterministic check established."
      decisive_evidence:
        - "Bounded, sanitized evidence supporting the proposed state."
      redaction_review: "Confirmed no raw transcript, secret, private source, or unredacted local path is included."
      # When based on captured observations, link original RC-* or legacy PC-* IDs:
      # source_observation_ids: []
      # A contradicted proposal must also add:
      # what_is_false: "What the accepted outcome asserted that is now false."
      # Further support when support is pending or the target is supported must add:
      # supplemental_reason: "What this evidence materially adds to adjudication beyond existing support."
      ---

      # Short verification proposal title

      Keep this proposal self-contained and limited to the named verification opportunity.
    MARKDOWN
  end

  def verification_decision_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: verification-decision
      verification_proposal_id: VP-YYYYMMDDTHHMMSSZ-abcdef
      verdict: reject # #{VERIFICATION_PROPOSAL_VERDICTS.join(", ")}
      rationale: "Why the evidence does or does not support the target's exact opportunity."
      reviewed_at: "YYYY-MM-DDTHH:MM:SSZ"
      # Optional adjudication notes may follow the closing frontmatter; omit when unused.
      ---
    MARKDOWN
  end

  def papercut_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: papercut
      source_scope: "Sanitized repository or task category; omit private names."
      kind: command # #{PAPERCUT_KINDS.join(", ")}
      observation: "Unexpected, avoidable friction and why it interrupted the task."
      impact: retry # #{PAPERCUT_IMPACTS.join(", ")}
      resolution: worked-around # #{PAPERCUT_RESOLUTIONS.join(", ")}
      workaround: "Optional concise workaround; remove this field when unresolved."
      owner_hint: unknown # #{PAPERCUT_OWNERS.join(", ")}
      redaction_review: "Confirmed no raw transcript, secret, private source, or unredacted local path is included."
      ---

      # Papercut observation

      Optional bounded evidence or context. Do not synthesize a skill candidate here.
    MARKDOWN
  end

  def decision_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: decision
      candidate_id: RC-YYYYMMDDTHHMMSSZ-abcdef
      verdict: defer
      rationale: "Why this verdict is the smallest justified outcome."
      reviewed_at: "YYYY-MM-DDTHH:MM:SSZ"
      related_candidate_ids: []
      owner: "skill-retro-triage"
      unresolved_decision: "" # Decision that current evidence cannot justify.
      review_trigger: "" # Concrete review condition and how the owner checks it.
      next_action: "" # Executable action when the review condition is met.
      close_condition: "" # Condition that resolves the action.
      # Complete the blanks for defer; remove all deferral fields for other verdicts.
      # Optional implementation-batch notes may follow the closing frontmatter; omit when unused.
      ---
    MARKDOWN
  end

  def accepted_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: accepted
      originating_candidate_ids:
        - RC-YYYYMMDDTHHMMSSZ-abcdef
      source_report_summary: "Sanitized summary of the accepted evidence."
      expected_behavior: "What the resulting workflow should do."
      observed_behavior: "What made the candidate useful."
      decisive_evidence:
        - "Sanitized decisive evidence."
      trigger: "When the guidance applies."
      non_trigger: "When it does not apply."
      destination: "Public source destination or no change."
      verification_opportunity: "Deterministic check or ordinary later-session observation."
      redaction_review: "Confirmed no raw transcript, secret, private source, or unredacted local path is included."
      disposition: accepted
      verification: unverified
      verification_basis: none
      implementation_commits: []
      # Optional unverified_claims lists remaining claim scopes. Omit when unassessed;
      # use [] only when assessed and no declared claims remain unverified.
      # Correction outcomes may add supersedes_accepted_ids. Contradicted
      # records must add a contradiction mapping; see state-protocol.md.
      ---

      # Accepted candidate

      Keep curated evidence concise. Update implementation commits only after
      the public source commit exists.
    MARKDOWN
  end

  def ledger_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: ledger-entry
      title: "Threshold-based maintenance observation"
      owner: "skill-retro-triage"
      status: open
      last_reviewed: "never"
      review_trigger: "Name the concrete review condition and the check the owner performs."
      evidence:
        - "Sanitized observation supporting continued monitoring."
      next_action: "Executable action when the review trigger fires."
      close_condition: "Condition that closes or promotes this entry."
      redaction_review: "Confirmed no raw transcript, secret, private source, or unredacted local path is included."
      ---

      # Threshold-based maintenance observation

      Keep this short and delete it when it no longer improves future judgment.
    MARKDOWN
  end

  def learning_audit_template
    <<~MARKDOWN
      ---
      schema_version: 1
      record_type: learning-audit
      audit_kind: learning-process # #{AUDIT_KINDS.join(", ")}
      summary: "Complete sanitized diagnosis in one sentence."
      findings:
        - "Sanitized finding and its disposition."
      unresolved_action_ids: []
      redaction_review: "Confirmed no raw transcript, secret, private source, or unredacted local path is included."
      ---

      # Completed system audit

      Keep the complete sanitized diagnosis here. Track each agreed unresolved
      executable follow-up with an owner, review condition, next action,
      and close condition as a deferral or ledger before recording the audit,
      then list its ID above.
    MARKDOWN
  end
end
