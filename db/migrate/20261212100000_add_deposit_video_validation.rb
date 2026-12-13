class AddDepositVideoValidation < ActiveRecord::Migration[8.1]
  def change
    change_table :deposit_videos, bulk: true do |table|
      table.bigint :duration_ms
      table.integer :width, :height
      table.string :video_codec, :audio_codec, :container_format, :validation_error_code
      table.decimal :frame_rate, precision: 12, scale: 6
      table.datetime :validated_at, :validation_started_at, :validation_requested_at
      table.uuid :validation_job_id
    end

    remove_check_constraint :deposit_videos, "status = 'uploaded'", name: "deposit_video_status"
    add_check_constraint :deposit_videos, <<~SQL.squish, name: "deposit_video_status"
      CASE status
        WHEN 'uploaded' THEN validation_started_at IS NULL AND
          (validation_error_code IS NULL OR (validation_error_code = 'validation_enqueue_failed' AND validation_job_id IS NULL))
        WHEN 'validating' THEN validation_started_at IS NOT NULL AND validation_job_id IS NOT NULL AND validation_error_code IS NULL
        WHEN 'validated' THEN validation_started_at IS NOT NULL AND validation_job_id IS NULL AND validation_error_code IS NULL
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
    add_check_constraint :deposit_videos, <<~SQL.squish, name: "deposit_video_validation_metadata"
      CASE WHEN status = 'validated' THEN COALESCE(
        duration_ms BETWEEN 1 AND 60000 AND width > 0 AND height > 0 AND video_codec ~ '^[a-z0-9_]{1,64}$'
        AND (audio_codec IS NULL OR audio_codec ~ '^[a-z0-9_]{1,64}$')
        AND (frame_rate IS NULL OR frame_rate BETWEEN 0.000001 AND 999999.999999)
        AND container_format = CASE content_type WHEN 'video/mp4' THEN 'mp4'
          WHEN 'video/quicktime' THEN 'mov' WHEN 'video/webm' THEN 'webm' END
        AND validated_at >= validation_started_at AND validated_at < expires_at, false)
      ELSE num_nonnulls(duration_ms, width, height, video_codec, audio_codec, frame_rate, container_format, validated_at) = 0
      END
    SQL
  end
end
