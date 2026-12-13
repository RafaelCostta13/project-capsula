require_relative "config/environment"

ApiProfile.validate_http!
run Rails.application
Rails.application.load_server
