class AddDepositVideoProcessing < ActiveRecord::Migration[8.1]
  def up
    change_table :deposit_videos, bulk: true do |t|
      t.string :video_profile, limit: 64
      t.string :compatibility_status, limit: 32
      t.string :compatibility_error_code, limit: 64
    end
    replace_validation_status("(validation_job_id IS NULL OR video_profile IS NULL)")
    add_check_constraint :deposit_videos, <<~SQL.squish, name: "deposit_video_compatibility"
      CASE WHEN video_profile IS NULL THEN num_nonnulls(compatibility_status, compatibility_error_code) = 0
      ELSE status = 'validated' AND COALESCE(
        (compatibility_status IN ('compatible', 'remux_required', 'transcoding_required') AND compatibility_error_code IS NULL) OR
        (compatibility_status = 'unsupported' AND compatibility_error_code IN ('unsupported_input_codec', 'unsupported_video_characteristics')), false)
      END
    SQL

    create_table :deposit_video_processings, id: :uuid, default: nil do |t|
      t.references :deposit_video, type: :uuid, null: false, index: { unique: true },
        foreign_key: { on_delete: :restrict }
      t.string :video_profile, limit: 64, null: false
      t.string :operation, limit: 16, null: false
      t.string :status, limit: 32, null: false
      t.string :output_storage_key, limit: 180
      t.bigint :output_byte_size
      t.string :output_content_type, limit: 32
      t.bigint :output_duration_ms
      t.integer :output_width
      t.integer :output_height
      t.string :output_video_codec, limit: 64
      t.string :output_audio_codec, limit: 64
      t.decimal :output_frame_rate, precision: 12, scale: 6
      t.string :processing_error_code, limit: 64
      t.string :processing_job_id, limit: 36, null: false
      t.integer :attempt_count, null: false, default: 0
      t.datetime :requested_at, null: false
      t.datetime :started_at
      t.datetime :completed_at
      t.timestamps
    end
    add_index :deposit_video_processings, :output_storage_key, unique: true, where: "output_storage_key IS NOT NULL"
    add_index :deposit_video_processings, :status, where: "status IN ('queued', 'processing')"
    add_check_constraint :deposit_video_processings, "uuid_extract_version(id) IS NOT DISTINCT FROM 4",
      name: "video_processing_uuid_v4"
    add_check_constraint :deposit_video_processings, "operation IN ('remux', 'transcode')", name: "video_processing_operation"
    add_check_constraint :deposit_video_processings, <<~SQL.squish, name: "video_processing_state"
      attempt_count >= 0 AND CASE status
      WHEN 'queued' THEN num_nonnulls(started_at, completed_at, processing_error_code) = 0
      WHEN 'processing' THEN attempt_count > 0 AND started_at >= requested_at AND started_at IS NOT NULL
        AND num_nonnulls(completed_at, processing_error_code) = 0
      WHEN 'processed' THEN attempt_count > 0 AND started_at >= requested_at AND completed_at >= started_at
        AND num_nonnulls(started_at, completed_at) = 2 AND processing_error_code IS NULL
      WHEN 'processing_failed' THEN processing_error_code IS NOT NULL AND completed_at IS NOT NULL
      WHEN 'cancelled' THEN completed_at IS NOT NULL AND processing_error_code IS NULL
      ELSE false END
    SQL
    add_check_constraint :deposit_video_processings, <<~SQL.squish, name: "video_processing_output"
      CASE WHEN status = 'processed' THEN COALESCE(
        output_storage_key ~ ('^temporary/processed-videos/[0-9a-f-]{36}/' || id::text || '/[0-9a-f-]{36}$') AND output_byte_size BETWEEN 1 AND 40000000 AND
        output_content_type = 'video/mp4' AND output_duration_ms BETWEEN 1 AND 60000 AND
        output_width BETWEEN 1 AND 1920 AND output_height BETWEEN 1 AND 1920 AND
        least(output_width, output_height) <= 1080 AND output_video_codec = 'h264' AND
        (output_audio_codec IS NULL OR output_audio_codec = 'aac') AND output_frame_rate > 0 AND output_frame_rate <= 30, false)
      ELSE num_nonnulls(output_storage_key, output_byte_size, output_content_type, output_duration_ms,
        output_width, output_height, output_video_codec, output_audio_codec, output_frame_rate) = 0 END
    SQL
  end

  def down
    execute "LOCK TABLE public.deposit_videos, public.deposit_video_processings IN ACCESS EXCLUSIVE MODE"
    if select_value("SELECT EXISTS (SELECT 1 FROM public.deposit_video_processings)")
      raise ActiveRecord::IrreversibleMigration, "O rollback perderia referências de processamento e resultados"
    end

    drop_table :deposit_video_processings
    remove_check_constraint :deposit_videos, name: "deposit_video_compatibility"
    execute "UPDATE deposit_videos SET validation_job_id = NULL WHERE status = 'validated' AND validation_job_id IS NOT NULL"
    replace_validation_status("validation_job_id IS NULL")
    remove_columns :deposit_videos, :video_profile, :compatibility_status, :compatibility_error_code
  end
  private

  def replace_validation_status(validated_job_check)
    remove_check_constraint :deposit_videos, name: "deposit_video_status"
    add_check_constraint :deposit_videos, <<~SQL.squish, name: "deposit_video_status"
      CASE status
        WHEN 'uploaded' THEN validation_started_at IS NULL AND
          (validation_error_code IS NULL OR (validation_error_code = 'validation_enqueue_failed' AND validation_job_id IS NULL))
        WHEN 'validating' THEN validation_started_at IS NOT NULL AND validation_job_id IS NOT NULL AND validation_error_code IS NULL
        WHEN 'validated' THEN validation_started_at IS NOT NULL AND #{validated_job_check} AND validation_error_code IS NULL
        WHEN 'rejected' THEN validation_started_at IS NOT NULL AND validation_job_id IS NULL AND
          COALESCE(validation_error_code IN ('invalid_container', 'invalid_media', 'duration_unavailable', 'duration_exceeded',
            'invalid_duration', 'video_stream_missing', 'invalid_video_dimensions', 'video_codec_unavailable'), false)
        WHEN 'validation_failed' THEN
          COALESCE(validation_error_code IN ('storage_unavailable', 'storage_object_missing', 'storage_size_mismatch',
            'probe_unavailable', 'probe_timeout', 'probe_resource_limit', 'probe_output_invalid', 'validation_interrupted',
            'validation_enqueue_failed', 'validation_internal_error'), false)
        ELSE false
      END
    SQL
  end
end
