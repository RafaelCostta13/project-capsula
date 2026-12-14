class AddDepositVideoApprovals < ActiveRecord::Migration[8.1]
  PREVIOUS_JOB_CHECK = "(validation_job_id IS NULL OR video_profile IS NULL)"
  JOB_CHECK = "(validation_job_id IS NULL OR video_profile IS NULL OR (compatibility_status IS NOT DISTINCT FROM 'compatible' AND content_sha256 IS NULL))"

  def up
    add_column :deposit_videos, :content_sha256, :string, limit: 64
    add_column :deposit_videos, :original_storage_status, :string, limit: 16, default: "available", null: false
    add_column :deposit_videos, :original_discarded_at, :datetime
    replace_validation_constraint(JOB_CHECK)
    add_check_constraint :deposit_videos, <<~SQL.squish, name: "video_original_storage"
      CASE original_storage_status
      WHEN 'available' THEN original_discarded_at IS NULL
      WHEN 'discard_pending' THEN status = 'validated' AND compatibility_status IN ('remux_required', 'transcoding_required')
        AND compatibility_status IS NOT NULL AND validation_job_id IS NULL AND original_discarded_at IS NULL
      WHEN 'discarded' THEN status = 'validated' AND compatibility_status IN ('remux_required', 'transcoding_required')
        AND compatibility_status IS NOT NULL AND validation_job_id IS NULL AND original_discarded_at IS NOT NULL
      ELSE false END
    SQL
    add_check_constraint :deposit_videos, <<~SQL.squish, name: "video_original_sha256"
      content_sha256 IS NULL OR (content_sha256 ~ '^[0-9a-f]{64}$' AND status = 'validated'
        AND compatibility_status IS NOT DISTINCT FROM 'compatible')
    SQL

    add_column :deposit_video_processings, :output_sha256, :string, limit: 64
    add_column :deposit_video_processings, :output_version_id, :uuid
    add_check_constraint :deposit_video_processings, <<~SQL.squish, name: "video_processing_identity"
      CASE WHEN num_nonnulls(output_sha256, output_version_id) = 0 THEN true ELSE COALESCE(
        status = 'processed' AND output_sha256 ~ '^[0-9a-f]{64}$' AND uuid_extract_version(output_version_id) = 4
        AND right(output_storage_key, 36) = output_version_id::text, false) END
    SQL
    add_index :deposit_video_processings, %i[deposit_video_id id output_version_id], unique: true,
      name: "index_video_processing_identity"

    create_table :deposit_video_approvals, id: :uuid, default: nil do |t|
      t.references :deposit_video, type: :uuid, null: false, index: { unique: true },
        foreign_key: { on_delete: :restrict }
      t.uuid :deposit_video_processing_id
      t.uuid :content_version_id, null: false
      t.string :source, limit: 9, null: false
      t.string :video_profile, limit: 64, null: false
      t.string :content_sha256, limit: 64, null: false
      t.bigint :byte_size, null: false
      t.datetime :approved_at, null: false
      t.timestamps
    end
    add_foreign_key :deposit_video_approvals, :deposit_video_processings,
      column: %i[deposit_video_id deposit_video_processing_id content_version_id],
      primary_key: %i[deposit_video_id id output_version_id], on_delete: :restrict, name: "fk_video_approval_processing"
    add_check_constraint :deposit_video_approvals, <<~SQL.squish, name: "video_approval_identity"
      uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND content_sha256 ~ '^[0-9a-f]{64}$'
        AND byte_size BETWEEN 1 AND 40000000 AND video_profile = 'video-profile-v1-dev'
        AND CASE source
        WHEN 'original' THEN deposit_video_processing_id IS NULL AND content_version_id = deposit_video_id
        WHEN 'processed' THEN deposit_video_processing_id IS NOT NULL
        ELSE false END
    SQL
  end

  def down
    execute "LOCK TABLE public.deposit_videos, public.deposit_video_processings, public.deposit_video_approvals IN ACCESS EXCLUSIVE MODE"
    if select_value(<<~SQL)
      SELECT EXISTS (SELECT 1 FROM public.deposit_video_approvals)
        OR EXISTS (SELECT 1 FROM public.deposit_videos WHERE original_storage_status <> 'available')
    SQL
      raise ActiveRecord::IrreversibleMigration, "O rollback perderia aprovações ou o estado de descarte de originais"
    end

    drop_table :deposit_video_approvals
    remove_index :deposit_video_processings, name: "index_video_processing_identity"
    remove_check_constraint :deposit_video_processings, name: "video_processing_identity"
    remove_columns :deposit_video_processings, :output_sha256, :output_version_id
    execute <<~SQL
      UPDATE public.deposit_videos SET validation_job_id = NULL
      WHERE status = 'validated' AND video_profile IS NOT NULL AND validation_job_id IS NOT NULL
    SQL
    replace_validation_constraint(PREVIOUS_JOB_CHECK)
    remove_check_constraint :deposit_videos, name: "video_original_storage"
    remove_check_constraint :deposit_videos, name: "video_original_sha256"
    remove_columns :deposit_videos, :content_sha256, :original_storage_status, :original_discarded_at
  end

  private

  def replace_validation_constraint(job_check)
    # PostgreSQL canonicalizes check expressions, so retain the same cases explicitly.
    remove_check_constraint :deposit_videos, name: "deposit_video_status"
    add_check_constraint :deposit_videos, <<~SQL.squish, name: "deposit_video_status"
      CASE status
        WHEN 'uploaded' THEN validation_started_at IS NULL AND
          (validation_error_code IS NULL OR (validation_error_code = 'validation_enqueue_failed' AND validation_job_id IS NULL))
        WHEN 'validating' THEN validation_started_at IS NOT NULL AND validation_job_id IS NOT NULL AND validation_error_code IS NULL
        WHEN 'validated' THEN validation_started_at IS NOT NULL AND #{job_check} AND validation_error_code IS NULL
        WHEN 'rejected' THEN validation_started_at IS NOT NULL AND validation_job_id IS NULL AND
          COALESCE(validation_error_code IN ('invalid_container', 'invalid_media', 'duration_unavailable', 'duration_exceeded',
            'invalid_duration', 'video_stream_missing', 'invalid_video_dimensions', 'video_codec_unavailable'), false)
        WHEN 'validation_failed' THEN
          COALESCE(validation_error_code IN ('storage_unavailable', 'storage_object_missing', 'storage_size_mismatch',
            'probe_unavailable', 'probe_timeout', 'probe_resource_limit', 'probe_output_invalid', 'validation_interrupted',
            'validation_enqueue_failed', 'validation_internal_error'), false)
        ELSE false END
    SQL
  end
end
