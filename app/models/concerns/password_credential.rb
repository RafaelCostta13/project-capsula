module PasswordCredential
  extend ActiveSupport::Concern

  module Policy
    def password=(value)
      @rejected_password = !value.nil? && !Authentication::PasswordPolicy.acceptable?(value)
      super unless @rejected_password
    end

    def authenticate_password(candidate)
      Authentication::PasswordPolicy.valid_input?(candidate) && super
    end
    alias_method :authenticate, :authenticate_password
  end

  included do
    has_secure_password validations: false, reset_token: false
    prepend Policy
    validate :check_assigned_password
  end

  private

  def check_assigned_password
    errors.add(:password, :invalid) if @rejected_password
  end
end
