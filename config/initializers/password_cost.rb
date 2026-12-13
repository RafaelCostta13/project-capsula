BCrypt::Engine.cost = 12
ActiveModel::SecurePassword.min_cost = Rails.env.test?
