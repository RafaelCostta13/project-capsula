class CreateDepositVideos < ActiveRecord::Migration[8.1]
  def up
    create_table :deposit_videos, id: :uuid, default: nil do |t|
      t.references :deposit, type: :uuid, null: false, index: { unique: true }, foreign_key: { on_delete: :restrict }
      t.string :storage_key, null: false
      t.bigint :byte_size, null: false
      t.string :content_type, null: false
      t.string :status, null: false
      t.datetime :uploaded_at, null: false
      t.datetime :expires_at, null: false
      t.timestamps
      t.index :storage_key, unique: true
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "deposit_video_uuid_v4"
      t.check_constraint "storage_key = 'temporary/videos/' || deposit_id::text || '/' || id::text", name: "deposit_video_storage_key"
      t.check_constraint "byte_size BETWEEN 1 AND 67108864", name: "deposit_video_byte_size"
      t.check_constraint "content_type IN ('video/mp4', 'video/quicktime', 'video/webm')", name: "deposit_video_content_type"
      t.check_constraint "status = 'uploaded'", name: "deposit_video_status"
      t.check_constraint "expires_at = uploaded_at + interval '24 hours'", name: "deposit_video_expiry"
    end
  end

  def down
    execute "LOCK TABLE public.deposit_videos IN ACCESS EXCLUSIVE MODE"
    if select_value("SELECT EXISTS (SELECT 1 FROM public.deposit_videos)")
      raise ActiveRecord::IrreversibleMigration, "Preserve as referências dos vídeos antes de remover o schema"
    end

    drop_table :deposit_videos
  end
end
