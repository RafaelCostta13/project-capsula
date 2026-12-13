namespace :storage do
  desc "Prepara os dois buckets de objetos DEV"
  task prepare_dev: :environment do
    abort "A preparação de buckets exige RAILS_ENV=development" unless Rails.env.development?

    configurations = %i[primary secondary].map { |id| Storage::Configuration.new(id) }
    unless configurations.all?(&:authorized_dev_bucket?)
      abort "A preparação exige endpoints e buckets DEV autorizados"
    end
    configurations.each { |configuration| Storage::S3Adapter.new(configuration).prepare_dev_bucket }
  end
end
