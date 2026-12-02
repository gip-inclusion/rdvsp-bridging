require "rails_helper"

RSpec.describe "Admin: the links to send a partner's agents", :pipedrive_app, :rdvsp do
  let(:headers) do
    { "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "admin"),
      "User-Agent" => "Mozilla/5.0 (Macintosh) AppleWebKit/605.1.15 Version/18.0 Safari/605.1.15", }
  end
  let(:account) { create(:account) }

  def folded?(summary)
    get "/admin/accounts/#{account.id}", headers: headers
    response.body.include?("#{summary}</summary>")
  end

  it "folds the authorization link once an agent authorized the account, and while it holds" do
    expect(folded?("Lien d’autorisation")).to be(false)
    expect(response.body).to include("rdvsp-authorization-link")

    authorization = create(:rdvsp_authorization, account:)
    expect(folded?("Lien d’autorisation")).to be(true)

    authorization.update!(lost_at: Time.current)
    expect(folded?("Lien d’autorisation")).to be(false)
  end

  it "folds the installation link once an agent used the button" do
    expect(folded?("Lien d’installation pour d’autres utilisateurs")).to be(false)
    expect(response.body).to include("pipedrive-installation-link")

    create(:rdvsp_authorization, account:, provider_user_id: "501")
    expect(folded?("Lien d’installation pour d’autres utilisateurs")).to be(true)
    expect(response.body).to include("pipedrive-installation-link")
  end
end
