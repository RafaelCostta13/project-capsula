module EncryptedStorage
  class BucketSetup
    def call
      raise ApiProfile::Invalid, "Preparação restrita a DEV e TEST" unless Rails.env.local?

      prepare(:encrypted_setup_primary, :encrypted_ingest, :encrypted_repair_primary)
      prepare(:encrypted_setup_secondary, :encrypted_secondary, :encrypted_repair_secondary)
    rescue Aws::S3::Errors::ServiceError
      raise Storage::Errors::ConfigurationError, "Não foi possível aplicar a política do bucket de envelopes", cause: nil
    end

    private

    def prepare(setup_id, writer_id, repair_id)
      config = Storage::Configuration.new(setup_id)
      client = Storage::ClientFactory.build(config)
      Storage::S3Adapter.new(config, client:).prepare_dev_bucket
      resource = "arn:aws:s3:::#{config.bucket}/encrypted/v1/*"
      writers = { "encrypted-writer" => writer_id }
      writers["encrypted-repair"] = repair_id if ENV["RF024_SETUP"] == "true"
      statements = writers.keys.map do |principal|
        { Effect: "Allow", Principal: { AWS: "arn:aws:iam::000000000000:user/#{principal}" },
          Action: "s3:PutObject", Resource: principal == "encrypted-repair" ? "#{resource}/repair/*" : resource }
      end
      client.put_bucket_policy(bucket: config.bucket, policy: { Version: "2012-10-17", Statement: statements }.to_json)
      writers.each_value do |id|
        writer = Storage::ClientFactory.build(Storage::Configuration.new(id))
        verify_writer!(client, writer, config.bucket, corrective: id == repair_id)
      end
    end

    def verify_writer!(setup, writer, bucket, corrective:)
      prefix = "encrypted/v1/#{SecureRandom.uuid}"
      key = corrective ? "#{prefix}/repair/probe.bin" : "#{prefix}/probe.bin"
      verify_original_write_denied!(setup, writer, bucket, "#{prefix}/original.bin") if corrective
      writer.put_object(bucket:, key:, body: "rf023", if_none_match: "*")
      verify_condition!(writer, bucket, key)
      begin
        writer.delete_object(bucket:, key:)
        raise Storage::Errors::ConfigurationError, "A identidade de gravação possui permissão de exclusão"
      rescue Aws::S3::Errors::AccessDenied
        verify_bulk_delete_denied!(writer, bucket, key)
      end
    ensure
      setup.delete_object(bucket:, key:) if key
    end

    def verify_original_write_denied!(setup, writer, bucket, key)
      writer.put_object(bucket:, key:, body: "rf024")
      setup.delete_object(bucket:, key:)
      raise Storage::Errors::ConfigurationError, "A identidade corretiva possui acesso de escrita ao namespace original"
    rescue Aws::S3::Errors::AccessDenied
      true
    end

    def verify_condition!(writer, bucket, key)
      writer.put_object(bucket:, key:, body: "rf023-different", if_none_match: "*")
      Rails.logger.warn("rf023 code=s3_conditional_put_not_enforced")
    rescue Aws::S3::Errors::PreconditionFailed
      Rails.logger.info("rf023 code=s3_conditional_put_verified")
    end

    def verify_bulk_delete_denied!(writer, bucket, key)
      result = writer.delete_objects(bucket:, delete: { objects: [ { key: } ] })
      return if result.errors.first&.code == "AccessDenied"

      raise Storage::Errors::ConfigurationError, "A identidade de gravação possui permissão de exclusão em lote"
    rescue Aws::S3::Errors::AccessDenied
      true
    end
  end
end
