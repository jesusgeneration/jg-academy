require "rails_helper"

RSpec.describe "Admin resources" do
  describe "authorization" do
    it "hides organization management from plain users" do
      sign_in create(:user)

      get organizations_path
      expect(response).to redirect_to(root_path)

      get users_path
      expect(response).to redirect_to(root_path)
    end

    it "allows admins to manage them" do
      sign_in create(:user, :admin)

      get organizations_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "organizations CRUD" do
    before { sign_in create(:user, :admin) }

    it "creates an organization" do
      expect {
        post organizations_path, params: { organization: { name: "St. Peter's", description: "" } }
      }.to change(Organization, :count).by(1)
    end

    it "renders the new form" do
      get new_organization_path

      expect(response).to have_http_status(:ok)
    end

    it "renders the edit form" do
      get edit_organization_path(create(:organization))

      expect(response).to have_http_status(:ok)
    end

    it "updates an organization" do
      organization = create(:organization, name: "Old Name")

      patch organization_path(organization), params: { organization: { name: "New Name" } }

      aggregate_failures do
        expect(response).to redirect_to(organizations_path)
        expect(organization.reload.name).to eq("New Name")
      end
    end

    it "rejects blank names" do
      post organizations_path, params: { organization: { name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "deletes an organization without programs" do
      organization = create(:organization)

      expect {
        delete organization_path(organization)
      }.to change(Organization, :count).by(-1)

      expect(response).to redirect_to(organizations_path)
    end

    it "protects organizations with programs from deletion" do
      organization = create(:organization)
      create(:program, organization: organization)

      delete organization_path(organization)

      expect(response).to redirect_to(organizations_path)
      follow_redirect!
      expect(flash[:alert]).to be_present
      expect(Organization.exists?(organization.id)).to be(true)
    end

    it "shows member roles on the organization page" do
      organization = create(:organization)
      user = create(:user, email: "member@example.com")
      create(:organization_membership, :organiser, user: user, organization: organization)

      get organization_path(organization)

      aggregate_failures do
        expect(response.body).to include("member@example.com")
        expect(response.body).to include(">#{(I18n.t("activerecord.enums.organization_membership.role.organiser"))}</span>")
      end
    end
  end

  describe "users management" do
    let(:admin) { create(:user, :admin) }
    let(:organization) { create(:organization, name: "St. Martin's") }

    before { sign_in admin }

    it "renders the index" do
      create(:user, email: "visible@example.com")

      get users_path

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("visible@example.com")
      end
    end

    it "sorts by email descending" do
      create(:user, email: "anna@example.com")
      create(:user, email: "zara@example.com")

      get users_path, params: { sort: "email", direction: "desc" }

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body.index("zara@example.com")).to be < response.body.index("anna@example.com")
      end
    end

    it "falls back to email order for unknown sort keys" do
      create(:user, email: "zara@example.com")
      create(:user, email: "anna@example.com")

      get users_path, params: { sort: "bogus", direction: "desc" }

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body.index("anna@example.com")).to be < response.body.index("zara@example.com")
      end
    end

    it "creates a user with a system role and an organiser membership" do
      expect {
        post users_path, params: {
          user: {
            email: "newbie@example.com",
            password: "sup3rsecret!",
            password_confirmation: "sup3rsecret!",
            role: "user",
            organization_memberships_attributes: {
              "0" => { organization_id: organization.id, role: "organiser" }
            }
          }
        }
      }.to change(User, :count).by(1)

      new_user = User.find_by!(email: "newbie@example.com")
      membership = new_user.organization_memberships.sole
      aggregate_failures do
        expect(new_user.role).to eq("user")
        expect(membership.organization).to eq(organization)
        expect(membership.role).to eq("organiser")
        expect(new_user).to be_staff
      end
    end

    it "grants and revokes organizer roles through the edit form" do
      user = create(:user)
      membership = create(:organization_membership, user: user, organization: organization)

      patch user_path(user), params: {
        user: {
          organization_memberships_attributes: {
            "0" => { id: membership.id, organization_id: organization.id, role: "organiser" }
          }
        }
      }
      expect(membership.reload.role).to eq("organiser")

      patch user_path(user), params: {
        user: {
          organization_memberships_attributes: {
            "0" => { id: membership.id, organization_id: organization.id, role: "" }
          }
        }
      }

      aggregate_failures do
        expect(user.organization_memberships.exists?(membership.id)).to be(false)
        expect(user.reload).not_to be_organiser
      end
    end

    it "renders the edit form with a role select per organization" do
      user = create(:user)
      create(:organization_membership, :organiser, user: user, organization: organization)

      get edit_user_path(user)

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(CGI.escapeHTML(organization.name))
        expect(response.body).to include(I18n.t("activerecord.enums.organization_membership.role.organiser"))
        expect(response.body).to include('selected="selected"')
      end
    end

    it "renders the new form with a role select for every organization" do
      organization
      create(:organization, name: "Church B")

      get new_user_path

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body.scan(I18n.t("users.form.not_a_member")).size).to eq(2)
      end
    end

    it "preselects not a member for every organization on the new form" do
      organization
      create(:organization, name: "Church B")

      get new_user_path

      expect(response.body.scan('<option selected="selected" value="">').size).to eq(2)
    end

    it "creates a user without memberships when no organization role is chosen" do
      expect {
        post users_path, params: {
          user: {
            email: "nomember@example.com",
            password: "sup3rsecret!",
            password_confirmation: "sup3rsecret!",
            role: "user",
            organization_memberships_attributes: {
              "0" => { organization_id: organization.id, role: "" }
            }
          }
        }
      }.to change(User, :count).by(1)

      expect(User.find_by!(email: "nomember@example.com").organization_memberships).to be_empty
    end

    it "deletes another user" do
      user = create(:user)

      expect {
        delete user_path(user)
      }.to change(User, :count).by(-1)

      expect(response).to redirect_to(users_path)
    end

    it "blocks admins from deleting their own account" do
      expect {
        delete user_path(admin)
      }.not_to change(User, :count)

      expect(response).to redirect_to(users_path)
      follow_redirect!
      expect(flash[:alert]).to include(I18n.t("users.destroy.cannot_delete_self"))
    end

    it "updates system role without requiring a password" do
      user = create(:user)
      other_organization = create(:organization, name: "St. Peter's")

      patch user_path(user), params: {
        user: {
          role: "admin",
          password: "",
          password_confirmation: "",
          organization_memberships_attributes: {
            "0" => { organization_id: other_organization.id, role: "" }
          }
        }
      }

      aggregate_failures do
        expect(user.reload).to be_admin
        expect(user.organizations).to be_empty
      end
    end

    it "confirms the selected pending users" do
      user = create(:user, :unconfirmed)

      patch bulk_confirm_users_path, params: { user_ids: [ user.id ] }

      aggregate_failures do
        expect(response).to redirect_to(users_path)
        expect(user.reload).to be_confirmed
      end
    end

    it "asks for a selection when no pending user is selected" do
      user = create(:user)

      patch bulk_confirm_users_path, params: { user_ids: [ user.id ] }

      aggregate_failures do
        expect(response).to redirect_to(users_path)
        follow_redirect!
        expect(flash[:alert]).to eq(I18n.t("users.bulk_confirm.none_selected"))
      end
    end

    it "lets pending users be selected for confirmation on the index" do
      pending_user = create(:user, :unconfirmed)

      get users_path

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(I18n.t("users.index.bulk_confirm"))
        expect(response.body).to include(bulk_confirm_users_path)
        expect(response.body).to include(%(value="#{pending_user.id}"))
      end
    end

    it "blocks non-admins from confirming users" do
      sign_in create(:user)
      pending_user = create(:user, :unconfirmed)

      patch bulk_confirm_users_path, params: { user_ids: [ pending_user.id ] }

      aggregate_failures do
        expect(response).to redirect_to(root_path)
        expect(pending_user.reload).not_to be_confirmed
      end
    end
  end

  describe "organizations ordering" do
    before { sign_in create(:user, :admin) }

    it "lists organizations with the most programs first, then most members" do
      busy_few = create(:organization, name: "Busy Few Org")
      create_list(:program, 2, organization: busy_few)
      create(:organization_membership, organization: busy_few)
      busy_many = create(:organization, name: "Busy Many Org")
      create_list(:program, 2, organization: busy_many)
      create_list(:organization_membership, 3, organization: busy_many)
      quiet = create(:organization, name: "Quiet Org")
      create(:program, organization: quiet)

      get organizations_path

      body = response.body
      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(body.index(busy_many.name)).to be < body.index(busy_few.name)
        expect(body.index(busy_few.name)).to be < body.index(quiet.name)
      end
    end

    it "sorts by name descending" do
      create(:organization, name: "Alpha Org")
      create(:organization, name: "Zulu Org")

      get organizations_path, params: { sort: "name", direction: "desc" }

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body.index("Zulu Org")).to be < response.body.index("Alpha Org")
      end
    end

    it "falls back to activity order for unknown sort keys" do
      busy = create(:organization, name: "Busy Fallback Org")
      create_list(:program, 2, organization: busy)
      idle = create(:organization, name: "Idle Fallback Org")

      get organizations_path, params: { sort: "bogus", direction: "desc" }

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body.index(busy.name)).to be < response.body.index(idle.name)
      end
    end
  end
end
