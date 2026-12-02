Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  scope "caldav/:public_id", controller: :caldav, format: false do
    match "/", action: :home, via: :all, as: :caldav_home
    match "calendar", action: :calendar, via: :all, as: :caldav_calendar
    match "calendar/:name", action: :event, via: :all, as: :caldav_event, constraints: { name: %r{[^/]+} }
  end
  match ".well-known/caldav", to: redirect("/caldav/"), via: :all

  post "webhooks/pipedrive" => "pipedrive_webhooks#create", as: :pipedrive_webhook

  scope "rdvsp", controller: :rdvsp_authorizations do
    get "authorize/:token", action: :show, as: :rdvsp_authorization_link, constraints: { token: %r{[^/]+} }
    post "authorize/:token", action: :create, constraints: { token: %r{[^/]+} }
    get "callback", action: :callback, as: :rdvsp_callback
  end

  scope "agenda", controller: :caldav_setups do
    get ":token", action: :show, as: :caldav_setup, constraints: { token: %r{[^/]+} }
    post ":token", action: :create, constraints: { token: %r{[^/]+} }
  end

  scope "equipe", controller: :partner_sessions do
    # The token is a query parameter, which the request log filters, not a path segment, which it would show
    get "/", action: :show, as: :partner_link
    post "/", action: :create
    delete "/", action: :destroy, as: :partner_session
  end

  scope "pipedrive", controller: :pipedrive_app do
    get "prendre-rdv", action: :rdv_plan, as: :pipedrive_rdv_plan
    post "autoriser", action: :authorize, as: :pipedrive_authorize
    get "prendre-rdv/suite", action: :resume, as: :pipedrive_rdv_plan_resume
    get "retour/:token", action: :back, as: :pipedrive_back, constraints: { token: %r{[^/]+} }
    get "app/callback", action: :callback, as: :pipedrive_app_callback
  end
  get "integrations/pipedrive" => "pipedrive_app#install", as: :pipedrive_installation

  namespace :admin do
    root "accounts#index"
    get "google/connect" => "google#connect", as: :google_connect
    get "google/callback" => "google#callback", as: :google_callback
    resources :accounts, only: %i[index show new create update] do
      resources :connections, only: %i[new create]
      resource :rdvsp_authorization, only: :destroy
      resources :rdvsp_agent_authorizations, only: :destroy
      resource :rdvsp_organisation, only: %i[edit update]
      resource :rdv_activity_type, only: %i[edit update]
      resources :usager_imports, only: %i[new create]
      resources :partner_links, only: %i[create destroy]
    end
    resources :connections, only: %i[show update] do
      post :reset_password, on: :member
      post :caldav_link, on: :member
      post :rebuild, on: :member
      resources :ignored_rdvs, only: %i[new create]
    end
    resources :rdvs, only: [] do
      post :release, on: :member
    end
  end
end
