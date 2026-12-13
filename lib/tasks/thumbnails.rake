namespace :thumbnails do
  desc "Copia capas legadas antes da migração de schema, sem apagar os objetos de origem"
  task import_legacy: :environment do
    require "aws-sdk-s3"
    require "digest"
    require "uri"

    endpoint = ENV.fetch("THUMBNAIL_IMPORT_ENDPOINT")
    uri = URI.parse(endpoint)
    unless uri.is_a?(URI::HTTPS) || (Rails.env.development? && endpoint == "http://storage-primary:8333")
      abort "Endpoint de importação inválido"
    end

    client = Aws::S3::Client.new(endpoint:, force_path_style: true, region: ENV.fetch("THUMBNAIL_IMPORT_REGION", "us-east-1"),
      credentials: Aws::Credentials.new(ENV.fetch("THUMBNAIL_IMPORT_ACCESS_KEY_ID"), ENV.fetch("THUMBNAIL_IMPORT_SECRET_ACCESS_KEY")))
    files = Administration::ThumbnailFiles.new
    rows = ActiveRecord::Base.connection.select_all(<<~SQL)
      SELECT cover.id, cover.capsule_id, cover.byte_size, cover.sha256, cover.status,
             COALESCE(capsule.cover_id = cover.id AND capsule.state <> 'draft', false) AS publicly_visible
      FROM capsule_covers cover JOIN capsules capsule ON capsule.id = cover.capsule_id
    SQL

    imported = 0
    rows.each do |row|
      id = row.fetch("id")
      key = "covers/#{row.fetch('capsule_id')}/#{id}.webp"
      size = row.fetch("byte_size")
      # A origem é somente leitura. Não aceite mais bytes que o registro legado.
      body = +"".b
      client.get_object(bucket: ENV.fetch("THUMBNAIL_IMPORT_BUCKET", "capsule-dev-covers"), key:) do |chunk|
        abort "Capa legada #{id} excede o tamanho registrado" if body.bytesize + chunk.bytesize > size
        body << chunk
      end
      unless body.bytesize == size && Digest::SHA256.hexdigest(body) == row.fetch("sha256")
        abort "Capa legada #{id} diverge do registro"
      end

      files.write(id, body)
      files.write(id, body, public: true) if row.fetch("publicly_visible")
      imported += 1
    rescue Aws::S3::Errors::NoSuchKey
      abort "Capa legada #{id} indisponível" unless row.fetch("status") == "pending"
    end
    puts "#{imported} capas verificadas e copiadas"
  end
end
