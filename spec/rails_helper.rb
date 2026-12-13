ENV["RAILS_ENV"] ||= "test"
abort "O RSpec exige RAILS_ENV=test" unless ENV["RAILS_ENV"] == "test"

require_relative "../config/environment"
require "rspec/rails"

ActiveRecord::Migration.check_all_pending!

RSpec.configure do |config|
  config.use_transactional_fixtures = true
end
