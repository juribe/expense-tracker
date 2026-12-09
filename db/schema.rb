# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_08_140000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"
  enable_extension "pgcrypto"

  create_table "active_storage_attachments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "activity_classifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "normalized_name", null: false
    t.string "original_name"
    t.uuid "category_id"
    t.string "subcategory"
    t.decimal "confidence", precision: 4, scale: 3
    t.string "source", default: "ai", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_activity_classifications_on_category_id"
    t.index ["user_id", "normalized_name"], name: "index_activity_classifications_on_user_id_and_normalized_name", unique: true
  end

  create_table "ai_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id"
    t.string "task", null: false
    t.string "strategy", null: false
    t.string "provider"
    t.string "model"
    t.string "status", default: "ok", null: false
    t.integer "input_tokens"
    t.integer "output_tokens"
    t.integer "latency_ms"
    t.decimal "confidence", precision: 4, scale: 3
    t.boolean "escalated", default: false, null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "prompt"
    t.text "output"
    t.index ["created_at"], name: "index_ai_requests_on_created_at"
    t.index ["strategy"], name: "index_ai_requests_on_strategy"
    t.index ["task"], name: "index_ai_requests_on_task"
    t.index ["user_id"], name: "index_ai_requests_on_user_id"
  end

  create_table "alert_preferences", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.boolean "budget_threshold_enabled", default: true, null: false
    t.boolean "budget_exceeded_enabled", default: true, null: false
    t.boolean "spending_increase_enabled", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_alert_preferences_on_user_id", unique: true
  end

  create_table "balance_adjustments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "money_source_id", null: false
    t.date "effective_date", null: false
    t.decimal "delta", precision: 14, scale: 2, null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["money_source_id"], name: "index_balance_adjustments_on_money_source_id"
    t.index ["user_id", "money_source_id", "effective_date"], name: "index_balance_adjustments_on_user_source_date"
    t.index ["user_id"], name: "index_balance_adjustments_on_user_id"
  end

  create_table "budgets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "category_id", null: false
    t.decimal "monthly_amount", precision: 14, scale: 2, null: false
    t.string "period", default: "monthly", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_budgets_on_category_id"
    t.index ["user_id", "category_id"], name: "index_budgets_on_user_id_and_category_id", unique: true
    t.index ["user_id"], name: "index_budgets_on_user_id"
  end

  create_table "categories", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "parent_id"
    t.boolean "active", default: true, null: false
    t.uuid "user_id"
    t.boolean "is_default", default: false, null: false
    t.string "category_type"
    t.integer "expenses_count", default: 0, null: false
    t.jsonb "tags", default: [], null: false
    t.string "savings_potential"
    t.decimal "suggested_savings_percentage", precision: 5, scale: 2
    t.string "icon"
    t.index ["category_type"], name: "index_categories_on_category_type"
    t.index ["is_default"], name: "index_categories_on_is_default"
    t.index ["name"], name: "index_categories_on_name"
    t.index ["parent_id"], name: "index_categories_on_parent_id"
    t.index ["user_id"], name: "index_categories_on_user_id"
  end

  create_table "credit_accounts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "money_source_id", null: false
    t.decimal "credit_limit", precision: 14, scale: 2
    t.decimal "interest_rate", precision: 8, scale: 4
    t.string "interest_rate_type"
    t.string "card_brand"
    t.string "card_last_four"
    t.integer "statement_day"
    t.integer "payment_due_day"
    t.decimal "principal_amount", precision: 14, scale: 2
    t.decimal "outstanding_balance", precision: 14, scale: 2
    t.decimal "installment_amount", precision: 14, scale: 2
    t.integer "installment_count"
    t.string "payment_frequency"
    t.date "start_date"
    t.date "end_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "installments_paid"
    t.boolean "outstanding_usage_replayed", default: false, null: false
    t.boolean "interest_calculation_enabled", default: false, null: false
    t.integer "interest_calculation_day"
    t.index ["money_source_id"], name: "index_credit_accounts_on_money_source_id", unique: true
  end

  create_table "credit_extra_payments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "money_source_id", null: false
    t.date "date", null: false
    t.decimal "amount", precision: 14, scale: 2, null: false
    t.string "application_type", null: false
    t.decimal "principal_reduction", precision: 14, scale: 2, default: "0.0", null: false
    t.integer "installments_affected"
    t.jsonb "effect", default: {}, null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "funding_money_source_id"
    t.uuid "payment_id"
    t.uuid "expense_id"
    t.uuid "transfer_id"
    t.index ["expense_id"], name: "index_credit_extra_payments_on_expense_id"
    t.index ["funding_money_source_id"], name: "index_credit_extra_payments_on_funding_money_source_id"
    t.index ["money_source_id", "date"], name: "index_credit_extra_payments_on_money_source_id_and_date"
    t.index ["money_source_id"], name: "index_credit_extra_payments_on_money_source_id"
    t.index ["payment_id"], name: "index_credit_extra_payments_on_payment_id"
    t.index ["transfer_id"], name: "index_credit_extra_payments_on_transfer_id"
  end

  create_table "credit_projections", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "money_source_id", null: false
    t.boolean "estimated", default: false, null: false
    t.string "fingerprint", null: false
    t.jsonb "inputs", default: {}, null: false
    t.jsonb "schedule", default: {}, null: false
    t.jsonb "summary", default: {}, null: false
    t.jsonb "assumptions", default: [], null: false
    t.datetime "computed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["money_source_id"], name: "index_credit_projections_on_money_source_id", unique: true
  end

  create_table "credit_scenarios", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "money_source_id", null: false
    t.string "name", null: false
    t.string "kind", null: false
    t.jsonb "params", default: {}, null: false
    t.jsonb "results", default: {}, null: false
    t.datetime "computed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["money_source_id", "kind"], name: "index_credit_scenarios_on_money_source_id_and_kind"
    t.index ["money_source_id"], name: "index_credit_scenarios_on_money_source_id"
  end

  create_table "custom_financial_institutions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "institution_type"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "name"], name: "index_custom_financial_institutions_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_custom_financial_institutions_on_user_id"
  end

  create_table "email_forwarding_verifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "email_source_id"
    t.string "code"
    t.text "confirmation_url"
    t.string "sender_email"
    t.string "subject"
    t.string "message_id"
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email_source_id"], name: "index_email_forwarding_verifications_on_email_source_id"
    t.index ["user_id", "expires_at"], name: "index_email_forwarding_verifications_on_user_id_and_expires_at"
    t.index ["user_id"], name: "index_email_forwarding_verifications_on_user_id"
  end

  create_table "email_sources", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "source_type", default: "forwarding", null: false
    t.string "email"
    t.string "status", default: "pending_setup", null: false
    t.text "last_error"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "status"], name: "index_email_sources_on_user_id_and_status"
    t.index ["user_id"], name: "index_email_sources_on_user_id"
  end

  create_table "evaluation_cases", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "evaluation_run_id", null: false
    t.integer "row_number", null: false
    t.text "message", null: false
    t.jsonb "expected_json", default: {}, null: false
    t.jsonb "actual_json"
    t.jsonb "field_results", default: [], null: false
    t.string "status", default: "pending", null: false
    t.boolean "json_valid", default: false, null: false
    t.integer "latency_ms"
    t.integer "input_tokens"
    t.integer "output_tokens"
    t.decimal "cost", precision: 12, scale: 6
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "attempts", default: 0, null: false
    t.decimal "input_cost", precision: 12, scale: 6
    t.decimal "output_cost", precision: 12, scale: 6
    t.index ["evaluation_run_id", "row_number"], name: "index_evaluation_cases_on_evaluation_run_id_and_row_number", unique: true
    t.index ["evaluation_run_id", "status"], name: "index_evaluation_cases_on_evaluation_run_id_and_status"
    t.index ["evaluation_run_id"], name: "index_evaluation_cases_on_evaluation_run_id"
  end

  create_table "evaluation_runs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "dataset_name"
    t.string "dataset_version"
    t.string "provider"
    t.string "model"
    t.string "prompt_version"
    t.string "status", default: "pending", null: false
    t.integer "total_cases", default: 0, null: false
    t.jsonb "metrics", default: {}, null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "created_at"], name: "index_evaluation_runs_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_evaluation_runs_on_user_id"
  end

  create_table "expense_candidates", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.decimal "amount", precision: 10, scale: 2
    t.date "date"
    t.string "description"
    t.uuid "category_id"
    t.uuid "money_source_id"
    t.string "status", default: "needs_review", null: false
    t.string "source", default: "text", null: false
    t.float "confidence"
    t.jsonb "missing_fields", default: [], null: false
    t.text "original_input"
    t.text "original_text"
    t.uuid "expense_id"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "confirmed_at"
    t.datetime "discarded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "category_suggestion"
    t.index ["category_id"], name: "index_expense_candidates_on_category_id"
    t.index ["expense_id"], name: "index_expense_candidates_on_expense_id"
    t.index ["money_source_id"], name: "index_expense_candidates_on_money_source_id"
    t.index ["user_id", "created_at"], name: "index_expense_candidates_on_user_id_and_created_at"
    t.index ["user_id", "status"], name: "index_expense_candidates_on_user_id_and_status"
    t.index ["user_id"], name: "index_expense_candidates_on_user_id"
  end

  create_table "expense_clarification_candidates", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "expense_clarification_id", null: false
    t.uuid "expense_candidate_id", null: false
    t.jsonb "missing_fields", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expense_candidate_id"], name: "index_expense_clarification_candidates_on_expense_candidate_id"
    t.index ["expense_clarification_id", "expense_candidate_id"], name: "index_clarification_candidates_unique", unique: true
    t.index ["expense_clarification_id"], name: "idx_on_expense_clarification_id_cea0c05a63"
  end

  create_table "expense_clarifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "phone_number", null: false
    t.string "status", default: "pending", null: false
    t.text "question"
    t.integer "questions_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "original_message"
    t.string "pending_category_name"
    t.index ["status"], name: "index_expense_clarifications_on_status"
    t.index ["user_id"], name: "index_expense_clarifications_on_user_id"
    t.index ["user_id"], name: "index_expense_clarifications_on_user_pending", unique: true, where: "((status)::text = 'pending'::text)"
  end

  create_table "expense_playground_runs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "input_type", limit: 20, null: false
    t.string "input_label", limit: 200
    t.string "engine", limit: 30
    t.integer "duration_ms"
    t.string "status", limit: 20, default: "ok", null: false
    t.jsonb "candidate", default: {}, null: false
    t.jsonb "steps", default: {}, null: false
    t.jsonb "error_messages", default: [], null: false, array: true
    t.jsonb "warnings", default: [], null: false, array: true
    t.uuid "expense_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "candidates", default: [], null: false
    t.index ["created_at"], name: "index_expense_playground_runs_on_created_at"
    t.index ["expense_id"], name: "index_expense_playground_runs_on_expense_id"
    t.index ["user_id"], name: "index_expense_playground_runs_on_user_id"
  end

  create_table "expenses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "category_id", null: false
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.string "description"
    t.date "date", null: false
    t.string "frequency", default: "one_time"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_expenses_on_category_id"
    t.index ["user_id"], name: "index_expenses_on_user_id"
  end

  create_table "financial_chat_messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "financial_chat_id", null: false
    t.string "role", null: false
    t.text "content", null: false
    t.string "status", default: "complete", null: false
    t.string "error_message"
    t.string "model"
    t.integer "input_tokens"
    t.integer "output_tokens"
    t.integer "latency_ms"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["financial_chat_id", "created_at"], name: "index_financial_chat_messages_on_chat_id_and_created_at"
    t.index ["financial_chat_id"], name: "index_financial_chat_messages_on_financial_chat_id"
  end

  create_table "financial_chats", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_financial_chats_on_user_id", unique: true
  end

  create_table "financial_institutions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "canonical_name", null: false
    t.jsonb "aliases", default: [], null: false
    t.jsonb "domains", default: [], null: false
    t.jsonb "keywords", default: [], null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "slug", null: false
    t.string "institution_type"
    t.index ["canonical_name"], name: "index_financial_institutions_on_canonical_name", unique: true
    t.index ["institution_type"], name: "index_financial_institutions_on_institution_type"
    t.index ["slug"], name: "index_financial_institutions_on_slug", unique: true
  end

  create_table "financial_keywords", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "value", null: false
    t.string "category", null: false
    t.integer "weight", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category"], name: "index_financial_keywords_on_category"
    t.index ["value"], name: "index_financial_keywords_on_value", unique: true
  end

  create_table "financial_setups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.integer "current_step", default: 0, null: false
    t.string "status", default: "in_progress", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "status"], name: "index_financial_setups_on_user_id_and_status"
    t.index ["user_id"], name: "index_financial_setups_on_user_id"
  end

  create_table "financial_subject_patterns", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "value", null: false
    t.integer "weight", default: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["value"], name: "index_financial_subject_patterns_on_value", unique: true
  end

  create_table "gmail_connections", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "email", null: false
    t.string "google_account_id"
    t.string "access_token"
    t.string "refresh_token"
    t.datetime "token_expires_at"
    t.json "search_config", default: {}
    t.datetime "last_synced_at"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "syncing"
    t.json "last_sync_summary"
    t.json "setup_suggestions"
    t.index ["user_id", "email"], name: "index_gmail_connections_on_user_id_and_email", unique: true
    t.index ["user_id"], name: "index_gmail_connections_on_user_id"
  end

  create_table "gmf_monthly_accumulators", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "money_source_id", null: false
    t.integer "year", null: false
    t.integer "month", null: false
    t.decimal "total_debits", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "covered_by_exemption", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "taxable", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "gmf_generated", precision: 14, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "money_source_id", "year", "month"], name: "index_gmf_accumulators_unique_period", unique: true
  end

  create_table "gmf_uvt_years", primary_key: "year", id: :serial, force: :cascade do |t|
    t.decimal "value", precision: 12, scale: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "goal_allocations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "financial_goal_id", null: false
    t.uuid "pocket_id"
    t.decimal "amount", precision: 14, scale: 2, null: false
    t.date "date", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "idempotency_key"
    t.index ["financial_goal_id", "idempotency_key"], name: "index_goal_allocations_on_goal_and_idempotency", unique: true, where: "(idempotency_key IS NOT NULL)"
    t.index ["financial_goal_id"], name: "index_goal_allocations_on_financial_goal_id"
    t.index ["pocket_id", "date"], name: "index_goal_allocations_on_pocket_id_and_date"
    t.index ["pocket_id"], name: "index_goal_allocations_on_pocket_id"
  end

  create_table "goals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.decimal "target_amount", precision: 14, scale: 2, null: false
    t.date "target_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "pocket_id"
    t.integer "priority", default: 1, null: false
    t.string "category"
    t.string "status", default: "active", null: false
    t.index ["pocket_id"], name: "index_goals_on_pocket_id"
    t.index ["user_id", "name"], name: "index_goals_on_user_id_and_name"
    t.index ["user_id"], name: "index_goals_on_user_id"
  end

  create_table "help_article_indices", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "maglev_page_id", null: false
    t.string "locale", default: "es", null: false
    t.string "path", null: false
    t.string "category_path", null: false
    t.string "category_name", null: false
    t.string "title", null: false
    t.text "summary"
    t.text "search_text", null: false
    t.string "normalized_title", null: false
    t.string "normalized_summary"
    t.string "icon"
    t.string "cover_image_url"
    t.integer "position", default: 100, null: false
    t.boolean "featured", default: false, null: false
    t.boolean "popular", default: false, null: false
    t.datetime "published_at"
    t.datetime "page_updated_at"
    t.string "seo_title"
    t.string "meta_description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["locale", "category_path", "position"], name: "idx_on_locale_category_path_position_2446f66741"
    t.index ["locale", "path"], name: "index_help_article_indices_on_locale_and_path", unique: true
    t.index ["maglev_page_id"], name: "index_help_article_indices_on_maglev_page_id", unique: true
    t.index ["normalized_title"], name: "index_help_article_indices_on_normalized_title", opclass: :gin_trgm_ops, using: :gin
    t.index ["search_text"], name: "index_help_article_indices_on_search_text", opclass: :gin_trgm_ops, using: :gin
  end

  create_table "help_article_ratings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "maglev_page_id", null: false
    t.boolean "helpful", null: false
    t.string "fingerprint", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["maglev_page_id", "fingerprint"], name: "index_help_article_ratings_on_maglev_page_id_and_fingerprint", unique: true
  end

  create_table "help_category_indices", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "maglev_page_id", null: false
    t.string "locale", default: "es", null: false
    t.string "path", null: false
    t.string "name", null: false
    t.text "description"
    t.string "icon"
    t.string "image_url"
    t.integer "position", default: 100, null: false
    t.datetime "published_at"
    t.datetime "page_updated_at"
    t.string "seo_title"
    t.string "meta_description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["locale", "path"], name: "index_help_category_indices_on_locale_and_path", unique: true
    t.index ["locale", "position"], name: "index_help_category_indices_on_locale_and_position"
    t.index ["maglev_page_id"], name: "index_help_category_indices_on_maglev_page_id", unique: true
  end

  create_table "incomes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "category_id", null: false
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.string "description"
    t.date "date", null: false
    t.string "frequency", default: "one_time"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_incomes_on_category_id"
    t.index ["user_id"], name: "index_incomes_on_user_id"
  end

  create_table "maglev_assets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "filename"
    t.string "content_type"
    t.integer "width"
    t.integer "height"
    t.integer "byte_size"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "maglev_page_paths", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "maglev_page_id"
    t.string "locale", null: false
    t.string "value", null: false
    t.boolean "canonical", default: true
    t.index ["canonical", "locale", "value"], name: "canonical_speed"
    t.index ["canonical", "maglev_page_id", "locale"], name: "scoped_canonical_speed"
    t.index ["maglev_page_id"], name: "index_maglev_page_paths_on_maglev_page_id"
  end

  create_table "maglev_pages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.boolean "visible", default: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "title_translations", default: {}
    t.jsonb "seo_title_translations", default: {}
    t.jsonb "meta_description_translations", default: {}
    t.jsonb "sections_translations", default: {}
    t.integer "lock_version"
    t.jsonb "og_title_translations", default: {}
    t.jsonb "og_description_translations", default: {}
    t.jsonb "og_image_url_translations", default: {}
    t.datetime "published_at", precision: nil
    t.jsonb "published_payload", default: {}
    t.jsonb "canonical_url_translations", default: {}
    t.jsonb "meta_robots_translations", default: {}
  end

  create_table "maglev_sections_content_stores", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "container_id"
    t.string "container_type"
    t.jsonb "sections_translations", default: {}
    t.boolean "published", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["container_id", "container_type", "published"], name: "maglev_sections_content_stores_container_and_published", unique: true
  end

  create_table "maglev_sites", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "locales", default: []
    t.jsonb "sections_translations", default: {}
    t.integer "lock_version"
    t.jsonb "style", default: []
    t.datetime "published_at", precision: nil
  end

  create_table "mail_inbound_deliveries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "provider", null: false
    t.string "external_id", null: false
    t.string "status", default: "received", null: false
    t.text "raw_body"
    t.jsonb "headers", default: {}, null: false
    t.jsonb "params", default: {}, null: false
    t.uuid "user_id", null: false
    t.uuid "processed_email_id"
    t.integer "attempts", default: 0, null: false
    t.string "last_error"
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["processed_email_id"], name: "index_mail_inbound_deliveries_on_processed_email_id"
    t.index ["provider", "external_id"], name: "index_mail_inbound_deliveries_on_provider_and_external_id", unique: true
    t.index ["status"], name: "index_mail_inbound_deliveries_on_status"
    t.index ["user_id"], name: "index_mail_inbound_deliveries_on_user_id"
  end

  create_table "mcp_access_tokens", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.jsonb "scopes", default: ["read"], null: false
    t.datetime "last_used_at"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_mcp_access_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_mcp_access_tokens_on_user_id"
  end

  create_table "mcp_idempotency_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "idempotency_key", null: false
    t.string "tool_name", null: false
    t.string "request_digest", null: false
    t.jsonb "response", default: {}, null: false
    t.uuid "resource_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "idempotency_key"], name: "index_mcp_idempotency_records_on_user_id_and_idempotency_key", unique: true
    t.index ["user_id"], name: "index_mcp_idempotency_records_on_user_id"
  end

  create_table "mcp_tool_invocations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "mcp_access_token_id"
    t.string "tool_name", null: false
    t.string "status", null: false
    t.string "error_code"
    t.uuid "resource_id"
    t.jsonb "argument_keys", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["mcp_access_token_id"], name: "index_mcp_tool_invocations_on_mcp_access_token_id"
    t.index ["tool_name"], name: "index_mcp_tool_invocations_on_tool_name"
    t.index ["user_id", "created_at"], name: "index_mcp_tool_invocations_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_mcp_tool_invocations_on_user_id"
  end

  create_table "meta_pixel_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "event_id", null: false
    t.uuid "user_id"
    t.jsonb "custom_data", default: {}, null: false
    t.datetime "delivered_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["delivered_at"], name: "index_meta_pixel_events_on_delivered_at"
    t.index ["event_id"], name: "index_meta_pixel_events_on_event_id", unique: true
    t.index ["user_id", "delivered_at"], name: "index_meta_pixel_events_on_user_id_and_delivered_at"
    t.index ["user_id"], name: "index_meta_pixel_events_on_user_id"
  end

  create_table "money_source_recognition_identifiers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "money_source_recognition_id", null: false
    t.string "kind", null: false
    t.string "value", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "status", default: "confirmed", null: false
    t.string "origin", default: "user", null: false
    t.integer "observation_count", default: 1, null: false
    t.datetime "last_seen_at"
    t.index ["money_source_recognition_id", "kind", "position"], name: "index_mrs_identifiers_on_recognition_kind_position"
    t.index ["money_source_recognition_id", "kind", "value"], name: "index_mrs_identifiers_on_recognition_kind_value", unique: true
    t.index ["money_source_recognition_id"], name: "idx_on_money_source_recognition_id_39b1679ecd"
    t.index ["status"], name: "index_money_source_recognition_identifiers_on_status"
  end

  create_table "money_source_recognitions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "money_source_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["money_source_id"], name: "index_money_source_recognitions_on_money_source_id", unique: true
  end

  create_table "money_sources", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "kind", null: false
    t.string "bank"
    t.uuid "parent_id"
    t.decimal "starting_balance", precision: 12, scale: 2, default: "0.0", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "identifier"
    t.string "sub_kind"
    t.decimal "cached_balance", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "balance_offset", precision: 14, scale: 2, default: "0.0", null: false
    t.string "balance_offset_note"
    t.datetime "balance_offset_at"
    t.integer "transactions_count", default: 0, null: false
    t.string "institution_type"
    t.uuid "institution_id"
    t.string "institution_cached_name"
    t.boolean "gmf_exempt", default: false, null: false
    t.boolean "general", default: false, null: false
    t.datetime "deleted_at"
    t.datetime "starting_balance_set_at"
    t.index ["deleted_at"], name: "index_money_sources_on_deleted_at"
    t.index ["institution_type", "institution_id"], name: "index_money_sources_on_institution"
    t.index ["kind", "sub_kind"], name: "index_money_sources_on_kind_and_sub_kind"
    t.index ["parent_id"], name: "index_money_sources_on_parent_id"
    t.index ["user_id", "identifier"], name: "index_money_sources_on_user_id_and_identifier", unique: true
    t.index ["user_id", "kind"], name: "index_money_sources_on_user_id_and_kind"
    t.index ["user_id"], name: "index_money_sources_general_per_user", unique: true, where: "((general = true) AND (deleted_at IS NULL))"
    t.index ["user_id"], name: "index_money_sources_gmf_exempt_per_user", unique: true, where: "(gmf_exempt = true)"
    t.index ["user_id"], name: "index_money_sources_on_user_id"
  end

  create_table "onboarding_progresses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.jsonb "skipped_steps", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_onboarding_progresses_on_user_id", unique: true
  end

  create_table "payment_engine_audit_logs", force: :cascade do |t|
    t.string "actor_type"
    t.string "actor_id"
    t.string "action", null: false
    t.string "auditable_type"
    t.string "auditable_id"
    t.text "reason"
    t.jsonb "changes", default: {}
    t.jsonb "metadata", default: {}
    t.datetime "created_at", null: false
    t.index ["auditable_type", "auditable_id"], name: "idx_on_auditable_type_auditable_id_b454a00d56"
  end

  create_table "payment_engine_membership_types", force: :cascade do |t|
    t.string "name", null: false
    t.string "code", null: false
    t.text "description"
    t.string "status", default: "active", null: false
    t.integer "position", default: 0
    t.jsonb "metadata", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "payment_options_count", default: 0, null: false
    t.integer "memberships_count", default: 0, null: false
    t.index ["code"], name: "index_payment_engine_membership_types_on_code", unique: true
  end

  create_table "payment_engine_memberships", force: :cascade do |t|
    t.string "owner_type", null: false
    t.string "owner_id", null: false
    t.bigint "membership_type_id", null: false
    t.string "status", default: "active", null: false
    t.datetime "starts_at"
    t.datetime "expires_at"
    t.string "source", default: "manual"
    t.bigint "purchase_id"
    t.bigint "subscription_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["membership_type_id"], name: "index_payment_engine_memberships_on_membership_type_id"
    t.index ["owner_type", "owner_id"], name: "idx_pe_one_trial_per_owner", unique: true, where: "((source)::text = 'trial'::text)"
    t.index ["owner_type", "owner_id"], name: "index_payment_engine_memberships_on_owner_type_and_owner_id"
  end

  create_table "payment_engine_payment_options", force: :cascade do |t|
    t.bigint "membership_type_id", null: false
    t.string "name", null: false
    t.text "description"
    t.decimal "price", precision: 15, scale: 2, default: "0.0", null: false
    t.string "currency", default: "COP", null: false
    t.string "mode", default: "one_time", null: false
    t.string "interval", default: "month"
    t.integer "interval_count", default: 1
    t.integer "trial_days", default: 0
    t.string "status", default: "active", null: false
    t.integer "position", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "access_duration_count", default: 1, null: false
    t.string "access_duration_unit", default: "month", null: false
    t.index ["membership_type_id"], name: "index_payment_engine_payment_options_on_membership_type_id"
  end

  create_table "payment_engine_payments", force: :cascade do |t|
    t.bigint "purchase_id"
    t.string "provider_code"
    t.string "external_reference"
    t.decimal "amount", precision: 15, scale: 2, default: "0.0", null: false
    t.string "currency", default: "COP", null: false
    t.string "status", default: "pending", null: false
    t.string "payment_method"
    t.text "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["external_reference"], name: "index_payment_engine_payments_on_external_reference", unique: true, where: "((external_reference IS NOT NULL) AND ((external_reference)::text <> ''::text))"
    t.index ["purchase_id"], name: "index_payment_engine_payments_on_purchase_id"
  end

  create_table "payment_engine_provider_customers", force: :cascade do |t|
    t.string "owner_type", null: false
    t.string "owner_id", null: false
    t.string "provider_code", null: false
    t.string "external_customer_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id", "provider_code"], name: "idx_pe_provider_customers_unique", unique: true
  end

  create_table "payment_engine_providers", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.string "environment", default: "sandbox"
    t.boolean "active", default: false
    t.text "credentials"
    t.text "settings"
    t.jsonb "capabilities", default: {}
    t.datetime "last_activity_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_payment_engine_providers_on_code", unique: true
  end

  create_table "payment_engine_purchases", force: :cascade do |t|
    t.string "code", null: false
    t.string "owner_type", null: false
    t.string "owner_id", null: false
    t.bigint "payment_option_id"
    t.jsonb "commercial_snapshot", default: {}
    t.decimal "amount", precision: 15, scale: 2, default: "0.0", null: false
    t.string "currency", default: "COP", null: false
    t.string "status", default: "pending", null: false
    t.bigint "payment_id"
    t.bigint "membership_id"
    t.bigint "subscription_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_payment_engine_purchases_on_code", unique: true
    t.index ["owner_type", "owner_id"], name: "index_payment_engine_purchases_on_owner_type_and_owner_id"
    t.index ["payment_option_id"], name: "index_payment_engine_purchases_on_payment_option_id"
  end

  create_table "payment_engine_settings", force: :cascade do |t|
    t.string "default_currency", default: "COP"
    t.string "time_zone", default: "UTC"
    t.string "locale", default: "es"
    t.string "membership_policy", default: "single"
    t.string "expiration_policy", default: "end_of_period"
    t.integer "grace_days", default: 3
    t.string "cancellation_policy", default: "end_of_period"
    t.boolean "audit_enabled", default: true
    t.string "notification_email"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "payments_enabled", default: true, null: false
    t.boolean "paid_access_required", default: true, null: false
    t.boolean "free_trial_enabled", default: true, null: false
    t.integer "free_trial_duration_days", default: 60, null: false
    t.boolean "free_trial_requires_card", default: false, null: false
    t.boolean "free_trial_once_per_user", default: true, null: false
  end

  create_table "payment_engine_subscriptions", force: :cascade do |t|
    t.string "owner_type", null: false
    t.string "owner_id", null: false
    t.bigint "payment_option_id"
    t.string "provider_code"
    t.string "external_id"
    t.string "status", default: "active", null: false
    t.datetime "starts_at"
    t.datetime "next_billing_at"
    t.datetime "last_payment_at"
    t.datetime "last_failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id"], name: "index_payment_engine_subscriptions_on_owner_type_and_owner_id"
    t.index ["payment_option_id"], name: "index_payment_engine_subscriptions_on_payment_option_id"
  end

  create_table "payment_engine_webhook_events", force: :cascade do |t|
    t.string "provider_code", null: false
    t.string "external_id"
    t.string "event_type"
    t.string "status", default: "received", null: false
    t.jsonb "payload", default: {}
    t.text "processing_result"
    t.integer "attempts", default: 0
    t.datetime "received_at"
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider_code", "external_id"], name: "idx_pe_webhook_unique", unique: true
  end

  create_table "payments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "expense_id", null: false
    t.uuid "money_source_id", null: false
    t.date "date", null: false
    t.decimal "amount", precision: 14, scale: 2, null: false
    t.decimal "principal_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "interest_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "insurance_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "other_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.string "source", default: "manual", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "created_expense", default: false, null: false
    t.index ["expense_id", "money_source_id"], name: "index_payments_on_expense_and_target", unique: true
    t.index ["expense_id"], name: "index_payments_on_expense_id"
    t.index ["money_source_id"], name: "index_payments_on_money_source_id"
    t.index ["user_id"], name: "index_payments_on_user_id"
  end

  create_table "pending_whatsapp_connections", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_pending_whatsapp_connections_on_token_digest", unique: true
    t.index ["user_id"], name: "index_pending_whatsapp_connections_on_user_id"
  end

  create_table "premium_identities", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "identity_type", null: false
    t.string "fingerprint", null: false
    t.uuid "first_user_id"
    t.bigint "payment_engine_membership_id"
    t.datetime "first_used_at", null: false
    t.datetime "released_at"
    t.uuid "released_by_user_id"
    t.text "release_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fingerprint"], name: "index_premium_identities_on_fingerprint", unique: true
    t.index ["first_user_id"], name: "index_premium_identities_on_first_user_id"
    t.index ["payment_engine_membership_id"], name: "index_premium_identities_on_payment_engine_membership_id"
    t.index ["released_by_user_id"], name: "index_premium_identities_on_released_by_user_id"
    t.check_constraint "identity_type::text = ANY (ARRAY['account_email'::character varying, 'whatsapp'::character varying, 'gmail'::character varying, 'redirect_email'::character varying]::text[])", name: "premium_identities_identity_type_check"
  end

  create_table "processed_emails", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "expense_id"
    t.string "provider", default: "gmail", null: false
    t.string "message_id", null: false
    t.string "status", default: "processed", null: false
    t.text "payload"
    t.string "failure_reason"
    t.integer "attempts", default: 0, null: false
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expense_id"], name: "index_processed_emails_on_expense_id"
    t.index ["status"], name: "index_processed_emails_on_status"
    t.index ["user_id", "provider", "message_id"], name: "index_processed_emails_on_user_provider_message_id", unique: true
    t.index ["user_id"], name: "index_processed_emails_on_user_id"
  end

  create_table "reconciliation_snapshots", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "money_source_id", null: false
    t.string "period", null: false
    t.string "resolution", default: "unverified", null: false
    t.datetime "checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["money_source_id"], name: "index_reconciliation_snapshots_on_money_source_id"
    t.index ["user_id", "money_source_id", "period"], name: "idx_on_user_id_money_source_id_period_c7a140e6c1", unique: true
    t.index ["user_id"], name: "index_reconciliation_snapshots_on_user_id"
  end

  create_table "reconciliation_states", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "period", null: false
    t.string "status", default: "pending", null: false
    t.integer "pending_payments_count", default: 0, null: false
    t.integer "discrepancies_count", default: 0, null: false
    t.jsonb "snapshot", default: {}, null: false
    t.datetime "checked_at"
    t.boolean "stale", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "unverified_count", default: 0, null: false
    t.index ["user_id", "period"], name: "index_reconciliation_states_on_user_id_and_period", unique: true
    t.index ["user_id"], name: "index_reconciliation_states_on_user_id"
  end

  create_table "recovery_codes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "code_digest", null: false
    t.datetime "used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "used_at"], name: "index_recovery_codes_on_user_id_and_used_at"
    t.index ["user_id"], name: "index_recovery_codes_on_user_id"
  end

  create_table "recurring_templates", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "category_id", null: false
    t.string "kind", null: false
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.string "description"
    t.integer "payment_day"
    t.string "frequency", default: "monthly", null: false
    t.boolean "active", default: true, null: false
    t.string "source", default: "manual", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "money_source_id"
    t.index ["category_id"], name: "index_recurring_templates_on_category_id"
    t.index ["kind"], name: "index_recurring_templates_on_kind"
    t.index ["money_source_id"], name: "index_recurring_templates_on_money_source_id"
    t.index ["user_id", "kind"], name: "index_recurring_templates_on_user_id_and_kind"
    t.index ["user_id"], name: "index_recurring_templates_on_user_id"
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", null: false
    t.binary "payload", null: false
    t.datetime "created_at", null: false
    t.bigint "channel_hash", null: false
    t.index ["channel"], name: "index_solid_cable_messages_on_channel"
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "spending_alerts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "category_id", null: false
    t.string "kind", null: false
    t.string "month", null: false
    t.integer "pct", null: false
    t.decimal "amount", precision: 14, scale: 2, null: false
    t.decimal "previous_amount", precision: 14, scale: 2
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_spending_alerts_on_category_id"
    t.index ["user_id", "kind", "category_id", "month"], name: "index_spending_alerts_on_kind_category_month", unique: true
    t.index ["user_id", "read_at"], name: "index_spending_alerts_on_user_id_and_read_at"
    t.index ["user_id"], name: "index_spending_alerts_on_user_id"
  end

  create_table "spreadsheet_format_mappings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "fingerprint", null: false
    t.string "bank"
    t.jsonb "headers", default: [], null: false
    t.jsonb "mapping", default: {}, null: false
    t.decimal "confidence", precision: 4, scale: 3
    t.string "source", default: "ai", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "fingerprint"], name: "index_spreadsheet_format_mappings_on_user_id_and_fingerprint", unique: true
    t.index ["user_id"], name: "index_spreadsheet_format_mappings_on_user_id"
  end

  create_table "statement_format_mappings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "fingerprint", null: false
    t.string "bank"
    t.jsonb "anchors", default: [], null: false
    t.jsonb "sections", default: {}, null: false
    t.jsonb "row_spec", default: {}, null: false
    t.boolean "skip_income", default: true, null: false
    t.decimal "confidence", precision: 4, scale: 3
    t.string "source", default: "ai", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "summary_spec", default: {}, null: false
    t.integer "recipe_version", default: 0, null: false
    t.uuid "money_source_id", null: false
    t.index ["money_source_id"], name: "index_statement_format_mappings_on_money_source_id"
    t.index ["user_id", "money_source_id", "fingerprint"], name: "index_statement_format_mappings_source_fingerprint", unique: true
    t.index ["user_id"], name: "index_statement_format_mappings_on_user_id"
  end

  create_table "subcategory_saving_tips", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "subcategory_id", null: false
    t.string "title", null: false
    t.text "body", null: false
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["subcategory_id", "active"], name: "index_subcategory_saving_tips_on_subcategory_and_active"
    t.index ["subcategory_id", "position"], name: "index_subcategory_saving_tips_on_subcategory_and_position"
    t.index ["subcategory_id"], name: "index_subcategory_saving_tips_on_subcategory_id"
  end

  create_table "totp_credentials", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.text "secret", null: false
    t.bigint "last_used_timestamp", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_totp_credentials_on_user_id", unique: true
  end

  create_table "transaction_rules", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name"
    t.boolean "enabled", default: true, null: false
    t.integer "priority", default: 0, null: false
    t.string "merchant_contains"
    t.string "description_contains"
    t.uuid "money_source_condition_id"
    t.decimal "amount_gt", precision: 14, scale: 2
    t.decimal "amount_lt", precision: 14, scale: 2
    t.uuid "category_id"
    t.uuid "action_money_source_id"
    t.string "tag"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_transaction_rules_on_category_id"
    t.index ["priority"], name: "index_transaction_rules_on_priority", order: :desc
    t.index ["user_id"], name: "index_transaction_rules_on_user_id"
  end

  create_table "transactions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "category_id"
    t.date "date", null: false
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.string "kind", null: false
    t.string "description"
    t.string "source", default: "manual", null: false
    t.uuid "recurring_template_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "gmail_message_id"
    t.uuid "money_source_id"
    t.jsonb "applied_rule_ids", default: [], null: false
    t.uuid "rule_id"
    t.jsonb "tags", default: [], null: false
    t.boolean "recurring_paid_in_full", default: false, null: false
    t.uuid "idempotency_key"
    t.string "gmf_origin_type"
    t.uuid "gmf_origin_id"
    t.string "gmf_status"
    t.boolean "gmf_estimated", default: false, null: false
    t.string "gmf_bank_reference"
    t.index ["category_id"], name: "index_transactions_on_category_id"
    t.index ["date"], name: "index_transactions_on_date"
    t.index ["gmail_message_id"], name: "index_transactions_on_gmail_message_id"
    t.index ["idempotency_key"], name: "index_transactions_on_idempotency_key", unique: true
    t.index ["kind"], name: "index_transactions_on_kind"
    t.index ["money_source_id"], name: "index_transactions_on_money_source_id"
    t.index ["recurring_template_id"], name: "index_transactions_on_recurring_template_id"
    t.index ["user_id", "gmail_message_id", "amount", "date"], name: "index_transactions_gmail_dedup", unique: true, where: "(gmail_message_id IS NOT NULL)"
    t.index ["user_id", "gmf_origin_type", "gmf_origin_id"], name: "index_transactions_gmf_origin"
    t.index ["user_id", "kind", "date"], name: "index_transactions_on_user_id_and_kind_and_date"
    t.index ["user_id"], name: "index_transactions_on_user_id"
    t.check_constraint "(kind::text <> ALL (ARRAY['expense'::character varying::text, 'income'::character varying::text])) OR money_source_id IS NOT NULL", name: "transactions_money_source_presence"
  end

  create_table "transfers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "from_source_id", null: false
    t.uuid "to_source_id", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.date "date", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["from_source_id"], name: "index_transfers_on_from_source_id"
    t.index ["to_source_id"], name: "index_transfers_on_to_source_id"
    t.index ["user_id", "date"], name: "index_transfers_on_user_id_and_date"
    t.index ["user_id"], name: "index_transfers_on_user_id"
  end

  create_table "user_consents", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "consent_type", null: false
    t.string "document_version"
    t.boolean "granted", default: true, null: false
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "consent_type", "occurred_at"], name: "idx_on_user_id_consent_type_occurred_at_89448ca91e"
    t.index ["user_id"], name: "index_user_consents_on_user_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.jsonb "dismissed_rule_suggestions", default: [], null: false
    t.integer "financial_cycle_start_day", default: 1, null: false
    t.decimal "debt_capacity_target_percentage", precision: 5, scale: 2, default: "30.0", null: false
    t.decimal "debt_capacity_alert_percentage", precision: 5, scale: 2, default: "40.0", null: false
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.string "inbound_email_token"
    t.boolean "admin", default: false, null: false
    t.string "webauthn_id"
    t.string "money_tracking_mode", default: "detailed", null: false
    t.datetime "money_tracking_mode_selected_at"
    t.uuid "default_money_source_id"
    t.string "signup_source"
    t.jsonb "signup_attribution", default: {}, null: false
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["default_money_source_id"], name: "index_users_on_default_money_source_id"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["inbound_email_token"], name: "index_users_on_inbound_email_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["webauthn_id"], name: "index_users_on_webauthn_id", unique: true
    t.check_constraint "money_tracking_mode::text = ANY (ARRAY['simple'::character varying, 'detailed'::character varying]::text[])", name: "users_money_tracking_mode_check"
  end

  create_table "webauthn_credentials", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "external_id", null: false
    t.string "name", null: false
    t.text "public_key", null: false
    t.bigint "sign_count", null: false
    t.uuid "user_id", null: false
    t.integer "authentication_factor", limit: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["external_id"], name: "index_webauthn_credentials_on_external_id", unique: true
    t.index ["user_id"], name: "index_webauthn_credentials_on_user_id"
  end

  create_table "whatsapp_connections", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "whatsapp_identity_id", null: false
    t.datetime "connected_at"
    t.datetime "disconnected_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_whatsapp_connections_on_user_id"
    t.index ["whatsapp_identity_id"], name: "index_whatsapp_connections_on_identity_active", unique: true, where: "(disconnected_at IS NULL)"
  end

  create_table "whatsapp_identities", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "phone_number", null: false
    t.uuid "claimed_by_user_id"
    t.datetime "claimed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["claimed_by_user_id"], name: "index_whatsapp_identities_on_claimed_by_user_id"
    t.index ["phone_number"], name: "index_whatsapp_identities_on_phone_number", unique: true
  end

  create_table "whatsapp_inbound_messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "mid", null: false
    t.datetime "processed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["mid"], name: "index_whatsapp_inbound_messages_on_mid", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "activity_classifications", "categories"
  add_foreign_key "activity_classifications", "users"
  add_foreign_key "ai_requests", "users"
  add_foreign_key "alert_preferences", "users"
  add_foreign_key "balance_adjustments", "money_sources"
  add_foreign_key "balance_adjustments", "users"
  add_foreign_key "budgets", "categories"
  add_foreign_key "budgets", "users"
  add_foreign_key "categories", "users"
  add_foreign_key "credit_accounts", "money_sources"
  add_foreign_key "credit_extra_payments", "money_sources"
  add_foreign_key "credit_extra_payments", "money_sources", column: "funding_money_source_id"
  add_foreign_key "credit_extra_payments", "payments", on_delete: :cascade
  add_foreign_key "credit_extra_payments", "transactions", column: "expense_id", on_delete: :cascade
  add_foreign_key "credit_extra_payments", "transfers", on_delete: :cascade
  add_foreign_key "credit_projections", "money_sources"
  add_foreign_key "credit_scenarios", "money_sources"
  add_foreign_key "custom_financial_institutions", "users"
  add_foreign_key "email_forwarding_verifications", "email_sources"
  add_foreign_key "email_forwarding_verifications", "users"
  add_foreign_key "email_sources", "users"
  add_foreign_key "evaluation_cases", "evaluation_runs"
  add_foreign_key "evaluation_runs", "users"
  add_foreign_key "expense_candidates", "categories"
  add_foreign_key "expense_candidates", "money_sources"
  add_foreign_key "expense_candidates", "transactions", column: "expense_id", on_delete: :cascade
  add_foreign_key "expense_candidates", "users"
  add_foreign_key "expense_clarification_candidates", "expense_candidates", on_delete: :cascade
  add_foreign_key "expense_clarification_candidates", "expense_clarifications"
  add_foreign_key "expense_clarifications", "users"
  add_foreign_key "expense_playground_runs", "users"
  add_foreign_key "expenses", "categories"
  add_foreign_key "expenses", "users"
  add_foreign_key "financial_chat_messages", "financial_chats"
  add_foreign_key "financial_chats", "users"
  add_foreign_key "financial_setups", "users"
  add_foreign_key "gmail_connections", "users"
  add_foreign_key "gmf_monthly_accumulators", "money_sources"
  add_foreign_key "gmf_monthly_accumulators", "users"
  add_foreign_key "goal_allocations", "goals", column: "financial_goal_id"
  add_foreign_key "goal_allocations", "money_sources", column: "pocket_id"
  add_foreign_key "goals", "money_sources", column: "pocket_id"
  add_foreign_key "goals", "users"
  add_foreign_key "help_article_indices", "maglev_pages", on_delete: :cascade
  add_foreign_key "help_article_ratings", "maglev_pages", on_delete: :cascade
  add_foreign_key "help_category_indices", "maglev_pages", on_delete: :cascade
  add_foreign_key "incomes", "categories"
  add_foreign_key "incomes", "users"
  add_foreign_key "mail_inbound_deliveries", "processed_emails"
  add_foreign_key "mail_inbound_deliveries", "users"
  add_foreign_key "mcp_access_tokens", "users", on_delete: :cascade
  add_foreign_key "mcp_idempotency_records", "users", on_delete: :cascade
  add_foreign_key "mcp_tool_invocations", "mcp_access_tokens", on_delete: :nullify
  add_foreign_key "mcp_tool_invocations", "users", on_delete: :cascade
  add_foreign_key "meta_pixel_events", "users", on_delete: :cascade
  add_foreign_key "money_source_recognition_identifiers", "money_source_recognitions"
  add_foreign_key "money_source_recognitions", "money_sources"
  add_foreign_key "money_sources", "money_sources", column: "parent_id"
  add_foreign_key "money_sources", "users"
  add_foreign_key "onboarding_progresses", "users"
  add_foreign_key "payment_engine_memberships", "payment_engine_membership_types", column: "membership_type_id"
  add_foreign_key "payment_engine_payment_options", "payment_engine_membership_types", column: "membership_type_id"
  add_foreign_key "payment_engine_payments", "payment_engine_purchases", column: "purchase_id"
  add_foreign_key "payment_engine_purchases", "payment_engine_payment_options", column: "payment_option_id"
  add_foreign_key "payment_engine_subscriptions", "payment_engine_payment_options", column: "payment_option_id"
  add_foreign_key "payments", "transactions", column: "expense_id"
  add_foreign_key "pending_whatsapp_connections", "users"
  add_foreign_key "premium_identities", "payment_engine_memberships", on_delete: :nullify
  add_foreign_key "premium_identities", "users", column: "first_user_id", on_delete: :nullify
  add_foreign_key "premium_identities", "users", column: "released_by_user_id", on_delete: :nullify
  add_foreign_key "processed_emails", "transactions", column: "expense_id", on_delete: :nullify
  add_foreign_key "processed_emails", "users"
  add_foreign_key "reconciliation_snapshots", "money_sources"
  add_foreign_key "reconciliation_snapshots", "users"
  add_foreign_key "reconciliation_states", "users"
  add_foreign_key "recovery_codes", "users"
  add_foreign_key "recurring_templates", "categories"
  add_foreign_key "recurring_templates", "money_sources"
  add_foreign_key "recurring_templates", "users"
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "spending_alerts", "categories"
  add_foreign_key "spending_alerts", "users"
  add_foreign_key "spreadsheet_format_mappings", "users"
  add_foreign_key "statement_format_mappings", "money_sources"
  add_foreign_key "statement_format_mappings", "users"
  add_foreign_key "subcategory_saving_tips", "categories", column: "subcategory_id"
  add_foreign_key "totp_credentials", "users"
  add_foreign_key "transaction_rules", "categories"
  add_foreign_key "transaction_rules", "money_sources", column: "action_money_source_id"
  add_foreign_key "transaction_rules", "money_sources", column: "money_source_condition_id"
  add_foreign_key "transaction_rules", "users"
  add_foreign_key "transactions", "categories"
  add_foreign_key "transactions", "money_sources"
  add_foreign_key "transactions", "recurring_templates"
  add_foreign_key "transactions", "users"
  add_foreign_key "transfers", "money_sources", column: "from_source_id"
  add_foreign_key "transfers", "money_sources", column: "to_source_id"
  add_foreign_key "transfers", "users"
  add_foreign_key "user_consents", "users"
  add_foreign_key "users", "money_sources", column: "default_money_source_id", on_delete: :nullify
  add_foreign_key "webauthn_credentials", "users"
  add_foreign_key "whatsapp_connections", "users"
  add_foreign_key "whatsapp_connections", "whatsapp_identities"
  add_foreign_key "whatsapp_identities", "users", column: "claimed_by_user_id"
end
