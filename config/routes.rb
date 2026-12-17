Rails.application.routes.draw do
  namespace :api do
    namespace :v1, defaults: { format: :json } do
      get "health/live", to: "health#live"
      get "health/ready", to: "health#ready"
      if ApiProfile.admin?
        namespace :admin do
          get "capsules/:id/crypto/nonce-status", to: "nonce_status#show", format: false if Rails.env.local?
          get "capsules/:id/crypto/key/status", to: "capsule_keys#show", format: false if Rails.env.local?
          resources :capsules, only: %i[index show create], format: false
          patch "capsules/:id", to: "capsules#update", format: false
          post "capsules/:id/:transition", to: "capsules#transition", format: false,
            constraints: { transition: /publish|suspend|resume|unpublish/ }
          put "capsules/:id/cover", to: "capsules#replace_cover", format: false
          get "capsules/:id/cover", to: "capsules#show_cover", format: false
          delete "capsules/:id/cover", to: "capsules#remove_cover", format: false
          get "capsules/:id/crypto/parameters", to: "capsules#show_crypto_parameters", format: false
          get "capsules/:id/crypto/parameters/export", to: "capsules#export_crypto_parameters", format: false
          if Rails.env.local?
            get "storage/health", to: "storage_integrity#health", format: false
            get "storage/incidents", to: "storage_integrity#index", format: false
            get "storage/incidents/:id", to: "storage_integrity#show", format: false
            post "capsules/:id/crypto/parameters", to: "capsules#backfill_crypto_parameters", format: false
          end
          scope "auth", controller: "sessions" do
            post "login", action: :login, format: false
            post "mfa", action: :complete, format: false
            post "provision/setup", action: :initial_setup, format: false
            post "context/setup", action: :repair_setup, format: false
            post "context/confirm", action: :confirm_restricted, format: false
            delete "context", action: :cancel_context, format: false
            get "me", action: :identity, format: false
            delete "session", action: :logout, format: false
            post "proofs", action: :proof, format: false
            post "password", action: :change_password, format: false
            post "authenticator", action: :replacement, format: false
            post "authenticator/confirm", action: :confirm_replacement, format: false
            post "recovery_codes", action: :renew_codes, format: false
          end
        end
      elsif ApiProfile.custody? && Rails.env.local?
        post "admin/capsules/:id/crypto/key", to: "admin/capsule_keys#create", format: false
      elsif ApiProfile.current == "public"
        get "capsules", to: "catalog#index", format: false
        get "capsules/:id", to: "catalog#show", format: false
        resources :deposits, only: %i[index show], format: false
        post "deposits", to: "deposits#create", format: false if Rails.env.local?
        patch "deposits/:id", to: "deposits#update", format: false
        if Rails.env.local?
          get "deposits/:deposit_id/video", to: "deposits#show_video", format: false
          post "deposits/:deposit_id/video/validation", to: "deposits#validate_video", format: false
          get "deposits/:deposit_id/video/processing", to: "deposits#show_processing", format: false
          post "deposits/:deposit_id/video/processing", to: "deposits#request_processing", format: false
          post "deposits/:deposit_id/video/processing/cancel", to: "deposits#cancel_processing", format: false
          match "deposits/:deposit_id/video/preview", to: "deposits#preview_video", via: %i[get head], format: false
          get "deposits/:deposit_id/video/approval", to: "deposits#show_approval", format: false
          post "deposits/:deposit_id/video/approval", to: "deposits#approve_video", format: false
          delete "deposits/:deposit_id/video/approval", to: "deposits#revoke_approval", format: false
          put "deposits/:deposit_id/video", to: "deposits#upload_video", format: false
        end
        scope "registration", controller: "registration/registrations" do
          post "", action: :create, format: false
          post "resume", action: :resume, format: false
          get "me", action: :show, format: false
          post "verifications", action: :issue_verification, format: false
          post "verifications/:id/confirm", action: :confirm_verification, format: false
          patch "contacts", action: :update, format: false
          delete "session", action: :destroy, format: false
        end
        namespace :auth do
          scope "mfa", controller: "mfa" do
            get "", action: :show, format: false
            post "email_challenges", action: :email_challenge, format: false
            post "setup", action: :setup, format: false
            post "setup/confirm", action: :confirm_setup, format: false
            post "replacement", action: :replace, format: false
            post "recovery_codes", action: :renew, format: false
            post "disable", action: :disable, format: false
            post "proofs", action: :proof, format: false
            post "complete", action: :complete, format: false
          end
          scope "recovery", controller: "recovery" do
            post "", action: :start, format: false
            post "challenges", action: :challenge, format: false
            post "challenges/:id/confirm", action: :confirm, format: false
            post "complete", action: :complete, format: false
            post "code/challenges", action: :personal_challenge, format: false
            post "code", action: :personal_code, format: false
          end
          post "login", to: "sessions#create", format: false
          get "me", to: "sessions#show", format: false
          delete "logout", to: "sessions#destroy", format: false
        end
      end
    end
  end
end
