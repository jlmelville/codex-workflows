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

require "date"
require "digest"
require "fileutils"
require "json"
require "optparse"
require "securerandom"
require "tmpdir"
require "yaml"

require_relative "records"
require_relative "store"
require_relative "commands"
require_relative "exchange"

def usage(command = nil)
  details = case command
  when *RetroState::EXCHANGE_COMMANDS
    <<~TEXT
      Usage: retro-state.rb #{command}#{" --file SETTINGS.json" if RetroState::COMMANDS.fetch(command).access == :setup} [--root DIR]

      Settings contain only "directory" (absolute path to a dedicated synchronized
      folder) and "machine" (unique lowercase alias). Use exchange-init once on the
      first initialized local store. On another machine, exchange-preview validates
      the combined history without writing, then exchange-join publishes the union.
      Check exchange-status before processing. Use exchange-start once per approved
      batch, then exchange-finish to publish and release the advisory marker.
      exchange-send retries locally captured observations. No command confirms delivery.
    TEXT
  when "record-observation"
    <<~TEXT
      Usage: retro-state.rb record-observation --file PATH [--root DIR]

      Capture one observation using template observation; --file - reads standard input.
      Requires title, source_scope, observation, decisive_evidence and redaction_review.
      Preserve useful context in the body; no remedy, owner, confidence or skill classification
      is required. The helper creates an immutable, digested RC-* record in retrospectives/inbox.
      Existing identity and directory names remain for compatibility, without a promotion step.
      Review later uses prepare-decision and process; capture never accepts or verifies an outcome.
      Unset or blocked state returns validated paste-ready input with status 2.
    TEXT
  when "route-verification"
    "New legacy proposal creation is retired; use prepare-verification and record-verification.\n"
  when "record-verification"
    <<~TEXT
      Usage: retro-state.rb record-verification --file PATH | --id VP-ID [--root DIR]
             retro-state.rb record-verification --id VP-ID --reject --rationale TEXT
             retro-state.rb record-verification --id VP-ID --acknowledge-closure RC-ID
                            [--acknowledge-closure RC-ID ...] --rationale TEXT

      Apply a completed prepare-verification submission; --file - reads stdin.
      Requires processing authority, not capture authority. The review mapping binds one
      stable VP ID, apply verdict, rationale, UTC reviewed_at, and close_observation_ids.
      Source links preserve provenance; closure IDs explicitly select source RC observations
      whose entire review is complete. Empty closure IDs leave every source open. Legacy
      candidates and papercuts retain their existing closure commands.
      Rechecks target eligibility and original evidence under the shared writer lock. Saves
      reviewed intent in the existing inbox, applies and archives verification, then closes
      only selected observations. Original evidence and prior verification remain intact.
      Retry the unchanged input after any interruption, including a lost response. Once the
      inbox was published, --id resumes its stored review without the original input file.
      Keep the prepared ID; generating another submission is not a retry. Conflicting input
      or observation reviews fail. The queue retains interrupted submissions until closure
      completes. A completed retry is a no-op. No separate apply/reject file is required.

      Resolve interrupted work explicitly, with processing authority and a rationale.
      --reject archives unapplied intent without applying verification or closing sources.
      It cannot reject applied verification. --acknowledge-closure is only for applied
      verification and selected observations already completed by another review; open or
      deferred observations fail. It binds that exact record and preserves the other decision,
      then finishes remaining planned closures. Original intake, review and applied evidence
      remain intact. Resolutions require --id, cannot use --file, and are mutually exclusive.
      A normal retry resumes the stored resolution; changing its rationale is refused.
    TEXT

  when "prepare-decision"
    <<~TEXT
      Usage: retro-state.rb prepare-decision --id ID --verdict VERDICT
                                            [--rationale TEXT] [--root DIR]

      Print an editable Markdown/YAML decision for an observation or legacy candidate (RC-*) in inbox or
      deferred archive, or an existing legacy verification proposal (VP-*) in inbox.
      Review verdicts: #{RetroState::VERDICTS.join(", ")}.
      Verification verdicts: #{RetroState::VERIFICATION_PROPOSAL_VERDICTS.join(", ")}.
      Sets the ID and current UTC reviewed_at; reconsiderations must be newer.
      Optionally supply an already-reviewed, nonblank rationale; otherwise fill the blank.
      Deferrals keep safe structural defaults but leave the unresolved decision and
      substantive trigger/action fields blank. Complete them even when supplying a
      rationale; the draft cannot be processed until they are filled.
      Accepted or split observations require reviewed evidence_lineage and evidence_lineage_note.
      Decision templates have empty bodies; add optional notes and related IDs as needed.
      Preparation does not judge the verdict. Review and submit separately through
      process, reconsider, or process-verification; --decision - reads standard input.
    TEXT
  when "prepare-verification"
    <<~TEXT
      Usage: retro-state.rb prepare-verification --id SCR-ID --verification STATE [--root DIR]

      Print an editable Markdown/YAML proposal for the chosen accepted target and proposed
      supported or contradicted state. The target must currently be accepted or implemented,
      with an eligible verification transition. Context comments include its exact opportunity
      and applied/pending proposal IDs; use verification-context to review their evidence.
      Basis, claim, opportunity match, observation, evidence, title, scope, and redaction review
      remain blank. Contradiction adds blank what_is_false; support adds blank supplemental_reason
      when the target is supported or support is pending. Judge these fields deliberately.
      Prepares a stable VP identity and review time, a blank rationale,
      and an empty close_observation_ids list. Complete this single document and submit with
      record-verification --file PATH. Add source_observation_ids when using captured evidence;
      select only fully reviewed source observations for closure. Preserve the ID for retries.
      --reviewed is accepted for compatibility; preparation is always reviewed.
      Preparation writes no state, supplies no evidence claim and grants no processing authority.
    TEXT
  when "prepare-accepted"
    <<~TEXT
      Usage: retro-state.rb prepare-accepted --id RC-ID [--id RC-ID ...]
                                            --commit SHA [--commit SHA ...] [--root DIR]

      Print an incomplete Markdown/YAML draft for a new accepted record. Select archived
      candidates with accept/split verdicts or merge ancestry reaching a known accept/split.
      Missing or empty ancestry stays visible in review-queue but cannot establish acceptance.
      Read only selected origins and merge ancestors needed to resolve acceptance. Comments
      retain their evidence and reviewed triage, including the resolving acceptance rationale;
      originating_candidate_ids still contains only the explicitly selected origins.
      Multiple origins and split outcomes remain supported; existing accepted records do
      not consume an origin.

      Deduplicate selected IDs and commits. Commit SHAs must be 7-40 hexadecimal digits;
      this checks their shape, not existence, publication, or relationship to the outcome.
      No Git command or network access runs, and no accepted identity is allocated.
      Defaults: disposition accepted, verification unverified, basis none. Outcome fields,
      decisive evidence, and redaction review remain incomplete and cannot be recorded as-is.
      Frontmatter comments include prior evidence, reviewed triage, and preparation notes;
      record-accepted discards these comments automatically. Proposed destinations are not
      treated as final. Complete the outcome fields and evidence after verifying
      the public commits, then submit separately with record-accepted --file PATH.
      Use prepare-accepted-update for an existing accepted identity.
    TEXT
  when "prepare-accepted-update"
    <<~TEXT
      Usage: retro-state.rb prepare-accepted-update --id SCR-ID
                                                   [--commit SHA ...] [--destination TEXT]
                                                   [--root DIR]

      Print the accepted record as editable Markdown/YAML, removing only accepted_id
      and accepted_at by default. Repeat --commit to append 7-40 hexadecimal commit SHAs,
      normalized to lowercase and deduplicated while preserving prior commits.
      Supply --destination once to replace it with a nonblank curated destination string.
      Other metadata and the body, including evidence, verification, opportunity, and
      lineage, are preserved; legacy gaps remain visible. No Git or network check runs;
      verify publication and the final destination yourself. Preparation writes no state.
      Review edits, then submit separately through update-accepted --id ID --file PATH.
    TEXT
  when "show"
    <<~TEXT
      Usage: retro-state.rb show --id ID [--id ID ...] [--include-incoming] [--root DIR]

      Print JSON {root, records}: each record has id, relative path, frontmatter, body.
      Finds inbox and archived records; missing or ambiguous IDs fail without output.
      On the review owner, --include-incoming previews later observations alongside
      local work without importing them. Use validate for full state validation.
    TEXT
  when "snapshot"
    <<~TEXT
      Usage: retro-state.rb snapshot [--root DIR] > /tmp/retro-before.json

      Print JSON {snapshot_version, root, entries}, including hidden files and empty
      directories. Files use SHA-256; symlinks record targets and are never followed.
      Save outside the state root. Excludes permissions and timestamps; not atomic.
    TEXT
  when "compare"
    <<~TEXT
      Usage: retro-state.rb compare --file PATH [--allow-path PATH ...]
                                   [--allow-action ACTION:ID ...] [--root DIR]

      Compare this state root with snapshot JSON; --file - reads standard input.
      Print JSON {root, unchanged, matches, added, removed, modified, unexpected}.
      --allow-path permits an exact root-relative path to change; no globs or subtree
      matching. Supported --allow-action forms and exact permitted paths:
        process:RC-ID               Candidate inbox/archive plus shared writer lock.
        close-papercut:PC-ID         Papercut inbox/archive.
        reconsider:RC-ID            Candidate archive plus writer lock.
        record-accepted:SCR-ID       New accepted record only; no writer lock.
        update-accepted:SCR-ID       Accepted record plus writer lock.
        process-verification:VP-ID   Proposal inbox/archive plus writer lock; target for apply.
      The shared writer lock is audits/learning-process/artifact-cadence.lock.
      No action allowance permits changes to legacy cadence files.
      Verification allowances require a validated, completed archived proposal; missing
      or ambiguous records fail. Rejections permit no accepted-record changes. Use exact
      --allow-path allowances for interrupted verification recovery.
      Both allowance flags combine and repeat. IDs must match the operation's type.
      Allowed paths need not change; allowances do not prove the operation occurred or
      validate its result. Default: no changes permitted. Unrelated changes still fail.
      Exit 0 for matches, 1 for unexpected changes or operational errors, 2 for usage.
      Errors go to stderr without JSON; unexpected changes produce JSON without stderr.
    TEXT
  when "accepted-records"
    <<~TEXT
      Usage: retro-state.rb accepted-records [--destination TEXT ...] [--text TEXT ...]
                                           [--active-supported] [--root DIR]

      Match case-insensitive literal substrings in destinations and metadata/body text,
      including accepted IDs, originating candidate IDs, and implementation commits.
      Repeat either flag to match any term within its group; both groups must match
      when combined. Results are deduplicated in stable ID order.
      Requires --destination or --text; terms must not be blank.
      Default: include all dispositions and verification states.
      --active-supported: include only supported records whose disposition is
      accepted or implemented. Omit it for broader investigations.

      Print TSV: identity, disposition, verification, destination, expected behavior, path.
    TEXT
  when "verification-context"
    <<~TEXT
      Usage: retro-state.rb verification-context --destination TEXT [--destination TEXT ...]
                                                [--text TEXT ...] [--compact]
                                                [--limit N] [--offset N] [--root DIR]
             retro-state.rb verification-context --id ID [--id ID ...] [--root DIR]

      Discovery matches any case-insensitive destination substring, once per accepted
      identity. Includes accepted/implemented outcomes in every verification state.
      Optional --text matches any case-insensitive literal substring in expected_behavior
      or verification_opportunity. Text and destination filters must both match. Filtering
      happens before pagination; total and next_offset describe the filtered result.
      Print JSON {root, mode, destinations, texts, total, limit, offset, next_offset, records}.
      Default limit: 20; positive --limit and nonnegative --offset page stable ID order.
      Summaries include the exact opportunity, verification basis, applied proposal IDs,
      and pending proposal IDs/states/claims. Follow next_offset when more relevant
      records remain; do not treat the first page as complete coverage.
      Both discovery formats include supported_claims and contradicted_claims from
      validated applied proposals, each with verification_proposal_id, claim, and
      verification_basis. Noncompact discovery also includes each observation.
      These describe scoped evidence, not category-wide
      support; pending and rejected proposals never establish support. Positive evidence
      remains visible alongside contradictions. A legacy supported/contradicted status
      without matching typed provenance has null for that claim list, not invented claims.
      unverified_claims copies the accepted record's optional list of remaining scopes;
      null means unassessed, [] means assessed with no declared unverified scopes.
      Prose is not parsed to infer claims, and proposal application does not clear that list.
      --compact includes id, destination, expected_behavior, verification, verification_basis,
      and these three claim lists per record, with the same pagination and filtering.
      It omits verification_opportunity and claim observations. Use noncompact discovery
      or --id for the exact opportunity and evidence scope.
      The overall verification field does not certify every claim. Expand selected IDs
      before judging evidence.

      IDs may be accepted records (SCR-*) or inbox/archived verification proposals (VP-*).
      Proposal IDs resolve to their target; mixed IDs deduplicate targets in selected order.
      Print JSON {root, mode, records}. Each result contains accepted and verification_proposals
      with the original {id, path, frontmatter, body} records, as returned by show.
      Each proposal appears once; selected_verification_proposal_ids,
      applied_verification_proposal_ids, and pending_verification_proposal_ids preserve
      roles and ordering. Explicitly selected rejected proposals remain included.
      supported_claims and contradicted_claims contain the same summaries as noncompact
      discovery, including each observation. unverified_claims retains the accepted list
      or null when unassessed. Read proposal evidence, opportunity matches, and triage
      reasons before interpreting these summaries as support for a broader claim.
      Source text and metadata remain unchanged, including repeated evidence and body-only
      limits. No JSON pointers, shared text pools, or prose replacement maps are generated.
      Historical verification_context metadata is preserved as opaque source data; it no
      longer controls rendering or validation and cannot block retrieval or preparation.
      Historical dispositions remain inspectable; legacy support without proposal
      provenance has no applied IDs. Reads do not migrate or rewrite any stored evidence.
      Expanded proposals must match their record IDs and locations. Accepted and proposal
      documents are read once per invocation and reused; later calls read anew.
      Choose destinations or IDs; text filters, compact output, and pagination apply only
      to discovery. Literal filtering may omit relevant outcomes; adjust or omit terms
      when broader coverage is needed. Does not judge
      relevance, opportunity match, supplementation, or effectiveness. Use validate
      separately for full state validation; reads are not an atomic snapshot.
    TEXT
  when "review-queue"
    <<~TEXT
      Usage: retro-state.rb review-queue [--include-incoming] [--root DIR]

      Print TSV: type, identity, review trigger or intake summary, path.
      On the review owner, --include-incoming previews later observations alongside
      local work without importing them. Use show --include-incoming to inspect IDs.
      Includes pending candidates, open papercuts, verification proposals, deferrals,
      contradictions, drafts, ledgers, publication gaps, and a due artifact audit.
      Detailed intake commands remain available as filtered views. Queue presence
      neither authorizes processing nor requires draining unrelated intake. Use
      validate separately for full state validation.
    TEXT
  end
  if details
    return details + "\n--root defaults to #{RetroState::STATE_ENV}.\n"
  end

  <<~TEXT
    Usage: retro-state.rb COMMAND [options]

    Manage disposable Markdown state beneath #{RetroState::STATE_ENV}.

    Commands:
      exchange-init --file SETTINGS    Publish first store into an empty synchronized folder
      exchange-preview --file SETTINGS Check another store before joining (read only)
      exchange-join --file SETTINGS    Combine compatible stores and enable shared operation
      exchange-status                  Inspect local visibility, review marker and coverage
      exchange-send                    Retry unpublished observations
      exchange-start                   Import combined history and mark an authorized review
      exchange-finish                  Publish changed records and close that review
      show --id ID [--id ID ...]       Inspect selected records as JSON
      snapshot                         Print a JSON state inventory
      compare --file PATH              Compare inventory; exact path or action allowances
      prepare-decision --id ID --verdict VERDICT
                                        Print an editable candidate or verification decision
      prepare-verification --id SCR-ID --verification STATE
                                        Prepare one reviewed verification submission
      prepare-accepted --id RC-ID ... --commit SHA ...
                                        Prepare a new accepted-record draft from archived candidates
      prepare-accepted-update --id ID  Print an editable accepted-record replacement
      init                              Initialize the configured state root
      template TYPE                    Print an observation, decision,
                                        verification, verification-decision, accepted,
                                        ledger, or audit template
      record-observation --file PATH  Capture an observation from PATH, or - for standard input
      papercuts [--archive]            List open papercuts, or archived papercuts explicitly
      close-papercut --id ID --outcome OUTCOME --rationale TEXT
                                        Archive a papercut with a reviewed outcome
      route --file PATH                Compatibility route for observations and legacy candidate input
      pending                           List observations and legacy candidates
      process --id ID --decision PATH  Attach a reviewed decision and archive the original intake
      record-verification --file PATH | --id VP-ID
                                        Apply or resume one reviewed submission and optional closures
      pending-verifications            List validated verification proposals
      process-verification --id ID --decision PATH
                                        Apply or reject an existing legacy proposal
      reconsider --id ID --decision PATH
                                        Replace a deferred verdict and preserve its history
      record-accepted --file PATH       Store a curated accepted record
      update-accepted --id ID --file PATH
                                        Replace a curated record; preserve identity, acceptance
                                        date, and prior implementation commits
      accepted-records [--destination TEXT ...] [--text TEXT ...] [--active-supported]
                                        Match case-insensitive substrings in destinations or metadata/body
      verification-opportunities [--destination TEXT]
                                        List unverified outcomes; final column is pending support IDs:claims
      verification-context --destination TEXT ... | --id ID ...
                                        Page active outcomes or retrieve selected verification evidence
      record-ledger --file PATH         Store a maintenance ledger entry
      close-ledger --id ID --rationale TEXT
                                        Close a maintenance ledger entry
      record-audit --file PATH          Store a fresh completed sanitized system audit
      audits                            List completed system audits
      artifact-audit-status [--archive-threshold N]
                                        Report approximate cadence from retained first-review dates
      review-queue                      List all intake and unresolved executable learning work
      validate                          Validate the configured live state
      self-test                         Exercise the protocol in a temporary directory

    Common option:
      --root DIR  Override #{RetroState::STATE_ENV} for this invocation
      COMMAND --help  Show command help (inspection and preparation have focused help)
  TEXT
end

def parse_options!(parser, arguments)
  parser.parse!(arguments)
  return if arguments.empty?

  raise OptionParser::InvalidArgument, "unexpected argument: #{arguments.first}"
end

def reject_inapplicable_options!(command, provided)
  allowed = RetroState::COMMANDS.fetch(command).options
  unexpected = provided.select { |_option, present| present }.keys - allowed
  return if unexpected.empty?

  raise OptionParser::InvalidOption, "#{unexpected.first} is not valid for #{command}"
end

if ARGV.empty? || %w[-h --help].include?(ARGV.first)
  puts usage
  exit 0
end

command = ARGV.shift
spec = RetroState::COMMANDS[command]
unless spec
  warn "retro-state.rb: unknown command: #{command}"
  warn usage
  exit 2
end

root_override = nil
input_path = nil
record_id = nil
record_ids = []
include_incoming = false
implementation_commits = []
allowed_paths = []
allowed_actions = []
decision_path = nil
archive = false
reject_verification = false
acknowledge_closures = []
outcome = nil
rationale = nil
verdict = nil
proposed_verification = nil
reviewed = false
related_papercut_id = nil
related_candidate_id = nil
destination_filter = nil
destination_filters = []
text_filters = []
context_compact = false
active_supported = false
context_limit = 20
context_offset = 0
context_limit_explicit = false
context_offset_explicit = false
archive_threshold = RetroState::ARTIFACT_AUDIT_ARCHIVE_THRESHOLD
archive_threshold_explicit = false
parser = OptionParser.new do |opts|
  opts.on("--root DIR") { |value| root_override = value }
  opts.on("--file PATH") { |value| input_path = value }
  opts.on("--include-incoming") { include_incoming = true }
  opts.on("--id ID") do |value|
    record_id = value
    record_ids << value
  end
  opts.on("--commit SHA") { |value| implementation_commits << value }
  opts.on("--allow-path PATH") { |value| allowed_paths << value }
  opts.on("--allow-action ACTION:ID") { |value| allowed_actions << value }
  opts.on("--decision PATH") { |value| decision_path = value }
  opts.on("--archive") { archive = true }
  opts.on("--outcome OUTCOME") { |value| outcome = value }
  opts.on("--rationale TEXT") { |value| rationale = value }
  opts.on("--verdict VERDICT") { |value| verdict = value }
  opts.on("--reviewed") { reviewed = true }
  opts.on("--reject") { reject_verification = true }
  opts.on("--acknowledge-closure RC-ID") { |value| acknowledge_closures << value }
  opts.on("--verification STATE") do |value|
    raise OptionParser::InvalidArgument, "supply --verification at most once" if proposed_verification

    proposed_verification = value
  end
  opts.on("--related-papercut-id ID") { |value| related_papercut_id = value }
  opts.on("--related-candidate-id ID") { |value| related_candidate_id = value }
  opts.on("--destination TEXT") do |value|
    destination_filter = value
    destination_filters << value
  end
  opts.on("--text TEXT") { |value| text_filters << value }
  opts.on("--compact") { context_compact = true }
  opts.on("--active-supported") { active_supported = true }
  opts.on("--limit N", Integer) do |value|
    context_limit = value
    context_limit_explicit = true
  end
  opts.on("--offset N", Integer) do |value|
    context_offset = value
    context_offset_explicit = true
  end
  opts.on("--archive-threshold N", Integer) do |value|
    archive_threshold = value
    archive_threshold_explicit = true
  end
  opts.on("--help") do
    puts usage(command)
    exit 0
  end
end

begin
  type = ARGV.shift if command == "template"
  parse_options!(parser, ARGV)
  reject_inapplicable_options!(
    command,
    {
      "--root" => !root_override.nil?,
      "--file" => !input_path.nil?,
      "--id" => !record_id.nil?,
      "--include-incoming" => include_incoming,
      "--commit" => !implementation_commits.empty?,
      "--allow-path" => !allowed_paths.empty?,
      "--allow-action" => !allowed_actions.empty?,
      "--decision" => !decision_path.nil?,
      "--archive" => archive,
      "--outcome" => !outcome.nil?,
      "--rationale" => !rationale.nil?,
      "--verdict" => !verdict.nil?,
      "--verification" => !proposed_verification.nil?,
      "--reviewed" => reviewed,
      "--reject" => reject_verification,
      "--acknowledge-closure" => acknowledge_closures.any?,
      "--related-papercut-id" => !related_papercut_id.nil?,
      "--related-candidate-id" => !related_candidate_id.nil?,
      "--destination" => !destination_filter.nil?,
      "--text" => !text_filters.empty?,
      "--compact" => context_compact,
      "--active-supported" => active_supported,
      "--limit" => context_limit_explicit,
      "--offset" => context_offset_explicit,
      "--archive-threshold" => archive_threshold_explicit
    }
  )
  if command == "show" && record_ids.empty?
    raise OptionParser::MissingArgument, "--id ID"
  end
  if command == "compare" && !input_path
    raise OptionParser::MissingArgument, "--file PATH"
  end
  if %w[prepare-decision prepare-verification prepare-accepted-update].include?(command)
    raise OptionParser::MissingArgument, "--id ID" unless record_id
    raise OptionParser::InvalidArgument, "exactly one --id is required" unless record_ids.one?
  end
  if command == "prepare-decision" && !verdict
    raise OptionParser::MissingArgument, "--verdict VERDICT"
  end
  if command == "prepare-verification" && !proposed_verification
    raise OptionParser::MissingArgument, "--verification STATE"
  end
  if command == "prepare-accepted-update" && destination_filters.length > 1
    raise OptionParser::InvalidArgument, "supply --destination at most once"
  end
  if command == "prepare-accepted"
    raise OptionParser::MissingArgument, "--id RC-ID" if record_ids.empty?
    raise OptionParser::MissingArgument, "--commit SHA" if implementation_commits.empty?
  end
  if command == "verification-context"
    if destination_filters.empty? == record_ids.empty?
      raise OptionParser::InvalidArgument, "choose --destination TEXT or --id ID"
    end
    if destination_filters.any? { |destination| destination.strip.empty? }
      raise OptionParser::InvalidArgument, "--destination must not be blank"
    end
    if text_filters.any? { |text| text.strip.empty? }
      raise OptionParser::InvalidArgument, "--text must not be blank"
    end
    unless context_limit.positive? && context_offset >= 0
      raise OptionParser::InvalidArgument, "--limit must be positive and --offset must be nonnegative"
    end
    if !record_ids.empty? && (context_limit_explicit || context_offset_explicit || !text_filters.empty? || context_compact)
      raise OptionParser::InvalidArgument, "--text, --compact, --limit and --offset apply only to destination discovery"
    end
  end
  if command == "record-verification" && ((!input_path.nil? == !record_id.nil?) || record_ids.length > 1)
    raise OptionParser::InvalidArgument, "choose --file PATH or one --id VP-ID"
  end
  if command == "record-verification" && (reject_verification || acknowledge_closures.any? || rationale)
    unless record_id && !input_path && !rationale.nil? && reject_verification != acknowledge_closures.any?
      raise OptionParser::InvalidArgument, "resolution requires --id and --rationale with either --reject or --acknowledge-closure"
    end
  end
  if command == "record-audit" && !input_path
    raise OptionParser::MissingArgument, "--file PATH"
  end

  case command
  when "template"
    template = case type
    when "observation" then RetroState.observation_template
    when "decision" then RetroState.decision_template
    when "verification" then RetroState.verification_proposal_template
    when "verification-decision" then RetroState.verification_decision_template
    when "accepted" then RetroState.accepted_template
    when "ledger" then RetroState.ledger_template
    when "audit" then RetroState.learning_audit_template
    else raise RetroState::Error, "unknown template type: #{type}"
    end
    print template
  when "route-verification"
    raise RetroState::Error, "new legacy proposal creation is retired; use prepare-verification and record-verification with processing authority"
  when "self-test"
    require_relative "self-test"
    RetroState.self_test
    puts "Retro state self-test passed."
  else
    root = root_override || ENV[RetroState::STATE_ENV]
    if %w[route record-observation].include?(command) && RetroState.blank?(root)
      command_label = command
      raise RetroState::Error, "#{command_label} requires --file PATH" unless input_path

      data, body = RetroState.read_document(input_path)
      RetroState.validate_candidate(data, body, label: input_path, routed: false)
      if command == "record-observation" && data["record_type"] != "observation"
        raise RetroState::Error, "record-observation requires an observation; use template observation"
      end
      warn "#{RetroState::STATE_ENV} is not set; no state was written. Paste-ready observation follows."
      print RetroState.render_document(data, body)
      exit 2
    end

    local = RetroState::Store.new(root)
    if RetroState::EXCHANGE_COMMANDS.include?(command)
      setup = spec.access == :setup
      if setup && !input_path
        raise OptionParser::MissingArgument, "--file SETTINGS.json"
      end
      if command == "exchange-status" && !RetroState::Exchange.configured?(local)
        puts JSON.generate(mode: "local")
        exit 0
      end
      if setup == RetroState::Exchange.configured?(local)
        raise RetroState::Error, setup ? "already configured for exchange" : "local-only state"
      end
      exchange = RetroState::Exchange.load(local, input_path)
      if %w[exchange-status exchange-preview].include?(command)
        exchange.run(command)
      else
        local.coordinate { exchange.run(command) }
      end
      exit 0
    end
    operation = lambda do |store|
      case command
      when "prepare-decision"
        print store.prepare_decision(record_id, verdict, rationale: rationale)
      when "prepare-verification"
        print store.prepare_verification(record_id, proposed_verification)
      when "prepare-accepted"
        print store.prepare_accepted(record_ids, implementation_commits)
      when "prepare-accepted-update"
        print store.prepare_accepted_update(record_id, commits: implementation_commits, destination: destination_filter)
      when "show"
        puts JSON.pretty_generate(store.show(record_ids))
      when "snapshot"
        puts JSON.pretty_generate(store.snapshot)
      when "compare"
        result = store.compare(input_path, allowed_paths: allowed_paths, allowed_actions: allowed_actions)
        puts JSON.pretty_generate(result)
        exit(result.fetch("matches") ? 0 : 1)
      when "init"
        puts store.init
      when "route", "record-observation"
        raise RetroState::Error, "#{command} requires --file PATH" unless input_path

        data, body = RetroState.read_document(input_path)
        RetroState.validate_candidate(data, body, label: input_path, routed: false)
        if command == "record-observation" && data["record_type"] != "observation"
          raise RetroState::Error, "record-observation requires an observation; use template observation"
        end
        begin
          captured = store.route(input_path, document: [data, body])
        rescue RetroState::Error, Errno::EACCES, Errno::EPERM, Errno::EROFS, Errno::ENOSPC => e
          warn "Could not route to external state (#{e.message}); no state was written. Paste-ready observation follows."
          print RetroState.render_document(data, body)
          exit 2
        end
        puts captured
        if data["record_type"] == "observation" && RetroState::Exchange.configured?(store)
          begin
            RetroState::Exchange.load(store).send_observation(captured)
          rescue RetroState::Error, SystemCallError => e
            warn "Captured locally. Exchange failed (#{e.message}). Retry exchange-send. Do not recapture."
          end
        end
      when "papercuts"
        store.papercuts(archive: archive).each { |row| puts row.join("\t") }
      when "close-papercut"
        raise RetroState::Error, "close-papercut requires --id ID" unless record_id
        raise RetroState::Error, "close-papercut requires --outcome OUTCOME" unless outcome
        raise RetroState::Error, "close-papercut requires --rationale TEXT" unless rationale

        puts store.close_papercut(
          record_id,
          outcome: outcome,
          rationale: rationale,
          related_papercut_id: related_papercut_id,
          related_candidate_id: related_candidate_id
        )
      when "pending"
        store.pending.each { |id, title, path| puts [id, title, path].join("\t") }
      when "process"
        raise RetroState::Error, "process requires --id ID" unless record_id
        raise RetroState::Error, "process requires --decision PATH" unless decision_path

        puts store.process(record_id, decision_path)
      when "record-verification"
        puts store.record_verification(input_path, proposal_id: record_id, reject: reject_verification,
          acknowledge_closures: acknowledge_closures, rationale: rationale)
      when "pending-verifications"
        store.pending_verifications.each { |row| puts row.join("\t") }
      when "process-verification"
        raise RetroState::Error, "process-verification requires --id ID" unless record_id
        raise RetroState::Error, "process-verification requires --decision PATH" unless decision_path

        puts store.process_verification(record_id, decision_path)
      when "reconsider"
        raise RetroState::Error, "reconsider requires --id ID" unless record_id
        raise RetroState::Error, "reconsider requires --decision PATH" unless decision_path

        puts store.reconsider(record_id, decision_path)
      when "record-accepted"
        raise RetroState::Error, "record-accepted requires --file PATH" unless input_path

        puts store.record_accepted(input_path)
      when "update-accepted"
        raise RetroState::Error, "update-accepted requires --id ID" unless record_id
        raise RetroState::Error, "update-accepted requires --file PATH" unless input_path

        puts store.update_accepted(record_id, input_path)
      when "accepted-records"
        store.accepted_records_query(
          destinations: destination_filters, texts: text_filters, active_supported: active_supported
        ).each do |row|
          puts row.join("\t")
        end
      when "verification-opportunities"
        store.verification_opportunities(destination: destination_filter).each do |row|
          puts row.join("\t")
        end
      when "verification-context"
        puts JSON.pretty_generate(store.verification_context(
          destinations: destination_filters, record_ids: record_ids,
          texts: text_filters, compact: context_compact, limit: context_limit, offset: context_offset
        ))
      when "record-ledger"
        raise RetroState::Error, "record-ledger requires --file PATH" unless input_path

        puts store.record_ledger(input_path)
      when "close-ledger"
        raise RetroState::Error, "close-ledger requires --id ID" unless record_id
        raise RetroState::Error, "close-ledger requires --rationale TEXT" unless rationale

        puts store.close_ledger(record_id, rationale: rationale)
      when "record-audit"
        puts store.record_audit(input_path)
      when "audits"
        store.audits.each { |row| puts row.join("\t") }
      when "artifact-audit-status"
        status = store.artifact_audit_status(archive_threshold: archive_threshold)
        puts [
          status.fetch(:due) ? "due" : "not-due",
          status.fetch(:archives_since),
          status.fetch(:archive_threshold),
          status.fetch(:last_audit_id, "none"),
          status.fetch(:last_audit_path, "-")
        ].join("\t")
      when "review-queue"
        store.review_queue.each { |type, id, trigger, path| puts [type, id, trigger, path].join("\t") }
      when "validate"
        store.validate
        puts "Retro state validation passed."
      else
        raise RetroState::Error, "unhandled store operation: #{command}"
      end
    end
    if spec.access == :local || !RetroState::Exchange.configured?(local)
      operation.call(local)
    else
      RetroState::Exchange.load(local).read(command, include_incoming: include_incoming, &operation)
    end
  end
rescue OptionParser::ParseError => e
  warn "retro-state.rb: #{e.message}"
  warn usage(command)
  exit 2
rescue RetroState::Error, SystemCallError => e
  warn "retro-state.rb: #{e.message}"
  exit 1
end
