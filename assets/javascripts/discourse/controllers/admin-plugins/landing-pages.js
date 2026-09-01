import Controller from "@ember/controller";
import { action } from "@ember/object";
import { tracked } from "@glimmer/tracking";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";

class InterestRow {
  @tracked key = "";
  @tracked label = "";

  constructor(key = "", label = "") {
    this.key = key;
    this.label = label;
  }
}

export default class AdminPluginsLandingPagesController extends Controller {
  @tracked pages = [];
  @tracked placeholders = [];
  @tracked baseUrl = "";

  @tracked selectedId = null;
  @tracked isNew = false;
  @tracked loaded = false;
  @tracked saving = false;
  @tracked notice = null;
  @tracked error = null;

  // edit fields
  @tracked slug = "";
  @tracked title = "";
  @tracked enabled = false;
  @tracked robots = "noindex,nofollow";
  @tracked phoneParam = "phone";
  @tracked htmlBody = "";
  @tracked interests = [];
  @tracked resettable = false;

  bootstrap(model) {
    this.pages = model.pages || [];
    this.placeholders = model.placeholders || [];
    this.baseUrl = model.base_url || "";
    this.selectedId = null;
    this.isNew = false;
    this.loaded = false;
  }

  get placeholderHint() {
    return this.placeholders.map((p) => `{{${p}}}`).join("  ");
  }

  get canPreview() {
    return !this.isNew && this.slug;
  }

  async refreshList() {
    const data = await ajax("/admin/landing-pages.json");
    this.pages = data.pages || [];
  }

  loadFields(page) {
    this.slug = page.slug;
    this.title = page.title;
    this.enabled = page.enabled;
    this.robots = page.robots;
    this.phoneParam = page.phone_param;
    this.htmlBody = page.html_body || "";
    this.interests = (page.interests || []).map(
      (i) => new InterestRow(i.key, i.label)
    );
    this.resettable = page.resettable;
    this.loaded = true;
    this.notice = null;
    this.error = null;
  }

  @action
  async selectPage(id) {
    this.saving = true;
    try {
      const data = await ajax(`/admin/landing-pages/${id}.json`);
      this.selectedId = id;
      this.isNew = false;
      this.loadFields(data.page);
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.saving = false;
    }
  }

  @action
  newPage() {
    this.selectedId = null;
    this.isNew = true;
    this.loadFields({
      slug: "",
      title: "",
      enabled: false,
      robots: "noindex,nofollow",
      phone_param: "phone",
      html_body: "",
      interests: [],
      resettable: false,
    });
  }

  @action
  addInterest() {
    this.interests = [...this.interests, new InterestRow()];
  }

  @action
  removeInterest(row) {
    this.interests = this.interests.filter((it) => it !== row);
  }

  payload() {
    return {
      slug: this.slug,
      title: this.title,
      enabled: this.enabled,
      robots: this.robots,
      phone_param: this.phoneParam,
      html_body: this.htmlBody,
      interests: JSON.stringify(
        this.interests.map((r) => ({ key: r.key, label: r.label }))
      ),
    };
  }

  @action
  async save() {
    this.saving = true;
    this.error = null;
    this.notice = null;
    try {
      const data = this.isNew
        ? await ajax("/admin/landing-pages.json", {
            type: "POST",
            data: this.payload(),
          })
        : await ajax(`/admin/landing-pages/${this.selectedId}.json`, {
            type: "PUT",
            data: this.payload(),
          });
      this.isNew = false;
      this.selectedId = data.page.id;
      this.loadFields(data.page);
      await this.refreshList();
      this.notice = "Saved.";
    } catch (e) {
      this.error =
        e?.jqXHR?.responseJSON?.errors?.join(", ") ||
        e?.jqXHR?.responseJSON?.error ||
        "Save failed.";
      popupAjaxError(e);
    } finally {
      this.saving = false;
    }
  }

  @action
  async resetTemplate() {
    if (
      !window.confirm(
        "Replace the HTML body and interests with the built-in template? Your other edits stay."
      )
    ) {
      return;
    }
    this.saving = true;
    try {
      const data = await ajax(
        `/admin/landing-pages/${this.selectedId}/reset.json`,
        { type: "POST" }
      );
      this.loadFields(data.page);
      this.notice = "Reset to the built-in template.";
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.saving = false;
    }
  }

  @action
  async destroyPage() {
    if (
      !window.confirm(
        `Delete landing page "${this.slug}"? Visit and lead logs are kept.`
      )
    ) {
      return;
    }
    this.saving = true;
    try {
      await ajax(`/admin/landing-pages/${this.selectedId}.json`, {
        type: "DELETE",
      });
      this.selectedId = null;
      this.isNew = false;
      this.loaded = false;
      await this.refreshList();
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.saving = false;
    }
  }

  @action
  openPreview() {
    window.open(`/lp/${this.slug}?lp_preview=1`, "_blank", "noopener");
  }
}
