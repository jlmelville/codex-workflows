# frozen_string_literal: true

# codex-workflows: internal-skill-script: Command recognition, permitted flags and store access for retro-state.rb.

module RetroState
  Command = Data.define(:access, :options)

  # A local command targets this installation even when an exchange is enabled.
  # Review mutations require its active review. Reads may use a staged view.
  # Standalone commands need no live store. Setup joins or creates an exchange.
  COMMANDS = {
    "show" => Command.new(:read, %w[--root --id --include-incoming]),
    "snapshot" => Command.new(:local, %w[--root]),
    "compare" => Command.new(:local, %w[--root --file --allow-path --allow-action]),
    "prepare-decision" => Command.new(:read, %w[--root --id --verdict --rationale]),
    "prepare-verification" => Command.new(:read, %w[--root --id --verification --reviewed]),
    "prepare-accepted" => Command.new(:read, %w[--root --id --commit]),
    "prepare-accepted-update" => Command.new(:read, %w[--root --id --commit --destination]),
    "init" => Command.new(:local, %w[--root]),
    "template" => Command.new(:standalone, []),
    "record-observation" => Command.new(:local, %w[--root --file]),
    "papercuts" => Command.new(:read, %w[--root --archive]),
    "close-papercut" => Command.new(:review, %w[
      --root --id --outcome --rationale --related-papercut-id
      --related-candidate-id
    ]),
    "route" => Command.new(:local, %w[--root --file]),
    "pending" => Command.new(:read, %w[--root]),
    "process" => Command.new(:review, %w[--root --id --decision]),
    "route-verification" => Command.new(:standalone, %w[--root --file]),
    "record-verification" => Command.new(:review, %w[--root --file --id --reject --acknowledge-closure --rationale]),
    "pending-verifications" => Command.new(:read, %w[--root]),
    "process-verification" => Command.new(:review, %w[--root --id --decision]),
    "reconsider" => Command.new(:review, %w[--root --id --decision]),
    "record-accepted" => Command.new(:review, %w[--root --file]),
    "update-accepted" => Command.new(:review, %w[--root --id --file]),
    "accepted-records" => Command.new(:read, %w[--root --destination --text --active-supported]),
    "verification-opportunities" => Command.new(:read, %w[--root --destination]),
    "verification-context" => Command.new(:read, %w[--root --destination --id --text --compact --limit --offset]),
    "record-ledger" => Command.new(:review, %w[--root --file]),
    "close-ledger" => Command.new(:review, %w[--root --id --rationale]),
    "record-audit" => Command.new(:review, %w[--root --file]),
    "audits" => Command.new(:read, %w[--root]),
    "artifact-audit-status" => Command.new(:read, %w[--root --archive-threshold]),
    "review-queue" => Command.new(:read, %w[--root --include-incoming]),
    "validate" => Command.new(:read, %w[--root]),
    "self-test" => Command.new(:standalone, []),
    "exchange-init" => Command.new(:setup, %w[--root --file]),
    "exchange-preview" => Command.new(:setup, %w[--root --file]),
    "exchange-join" => Command.new(:setup, %w[--root --file]),
    "exchange-status" => Command.new(:exchange, %w[--root]),
    "exchange-send" => Command.new(:exchange, %w[--root]),
    "exchange-start" => Command.new(:exchange, %w[--root]),
    "exchange-finish" => Command.new(:exchange, %w[--root])
  }.freeze

  EXCHANGE_COMMANDS = COMMANDS.select { |_, spec| [:setup, :exchange].include?(spec.access) }.keys.freeze
end
