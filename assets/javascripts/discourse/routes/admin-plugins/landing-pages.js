import Route from "@ember/routing/route";
import { ajax } from "discourse/lib/ajax";

export default class AdminPluginsLandingPagesRoute extends Route {
  async model() {
    return await ajax("/admin/landing-pages.json");
  }

  setupController(controller, model) {
    super.setupController(controller, model);
    controller.bootstrap(model);
  }
}
