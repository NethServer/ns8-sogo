<!--
  Copyright (C) 2023 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("settings.title") }}</h2>
        <div class="title-description">
          {{ $t("settings.description") }}
        </div>
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getConfiguration">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-configuration')"
          :description="error.getConfiguration"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getStatus">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-status')"
          :description="error.getStatus"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <!-- novalidate: the browser check would stop Save before the bar shows the refused fields -->
        <cv-form
          novalidate
          @submit.prevent="configureModule"
          @mousedown.capture="markPointerPress"
          @focusin="keepFocusClear"
          :class="[
            'settings-form',
            { 'save-failed': error.configureModule || isSaveRefused },
          ]"
        >
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.web_access") }}</h3>
              <p>{{ $t("settings.web_access_description") }}</p>
            </div>
            <div class="section-body">
              <NsTextInput
                :label="$t('settings.SOGo_fqdn')"
                placeholder="sogo.example.org"
                v-model.trim="host"
                class="mg-bottom maxwidth"
                :invalid-message="$t(error.host)"
                :disabled="stillLoading"
                ref="host"
              />
              <NsToggle
                value="letsEncrypt"
                :label="core.$t('apps_lets_encrypt.request_https_certificate')"
                v-model="isLetsEncryptEnabled"
                :disabled="stillLoading"
                class="mg-bottom"
                ref="lets_encrypt"
              >
                <template #tooltip>
                  <div class="mg-bottom-sm">
                    {{ core.$t("apps_lets_encrypt.lets_encrypt_tips") }}
                  </div>
                  <div class="mg-bottom-sm">
                    <cv-link @click="goToCertificates">
                      {{ core.$t("apps_lets_encrypt.go_to_tls_certificates") }}
                    </cv-link>
                  </div>
                </template>
                <template slot="text-left">{{
                  $t("settings.disabled")
                }}</template>
                <template slot="text-right">{{
                  $t("settings.enabled")
                }}</template>
              </NsToggle>
              <NsInlineNotification
                v-if="isLetsEncryptCurrentlyEnabled && !isLetsEncryptEnabled"
                kind="warning"
                :title="
                  core.$t('apps_lets_encrypt.lets_encrypt_disabled_warning')
                "
                :description="
                  core.$t(
                    'apps_lets_encrypt.lets_encrypt_disabled_warning_description',
                    {
                      node: status.node_ui_name
                        ? status.node_ui_name
                        : status.node,
                    }
                  )
                "
                :showCloseButton="false"
                class="maxwidth"
              />
              <NsInlineNotification
                v-if="validationErrorDetails.length"
                kind="error"
                :title="core.$t('apps_lets_encrypt.cannot_obtain_certificate')"
                :showCloseButton="false"
                class="maxwidth"
                ref="certificateError"
              >
                <template #description>
                  <div class="flex flex-col gap-2">
                    <div
                      v-for="(detail, index) in validationErrorDetails"
                      :key="index"
                    >
                      {{ detail }}
                    </div>
                  </div>
                </template>
              </NsInlineNotification>
            </div>
          </cv-tile>
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.mail") }}</h3>
              <p>{{ $t("settings.mail_description") }}</p>
            </div>
            <div class="section-body">
              <NsInlineNotification
                v-if="isConfigLoaded && !mail_server_URL.length"
                kind="warning"
                :title="$t('settings.mail_module_misconfigured')"
                :description="
                  $t('settings.no_available_mail_domain_check_users')
                "
                :showCloseButton="false"
                class="maxwidth"
              />
              <NsComboBox
                v-model.trim="mail_server"
                :title="$t('settings.mail_server_fqdn')"
                :label="$t('settings.choose_mail_server')"
                :options="mail_server_URL"
                :autoFilter="true"
                :autoHighlight="true"
                :invalid-message="$t(error.mail_server)"
                :helper-text="$t('settings.choose_the_mail_server_to_use')"
                :disabled="stillLoading"
                class="mg-bottom maxwidth"
                ref="mail_server"
              />
              <div class="mg-bottom maxwidth">
                <NsToggle
                  value="auxiliary_account"
                  :label="$t('settings.auxiliary_account')"
                  v-model="isAuxiliaryAccountEnabled"
                  :disabled="stillLoading"
                  :formItem="false"
                >
                  <template slot="text-left">{{
                    $t("settings.disabled")
                  }}</template>
                  <template slot="text-right">{{
                    $t("settings.enabled")
                  }}</template>
                </NsToggle>
                <div class="bx--form__helper-text">
                  {{ $t("settings.auxiliary_account_tips") }}
                </div>
              </div>
            </div>
          </cv-tile>
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.administrators") }}</h3>
              <p>{{ $t("settings.administrators_description") }}</p>
            </div>
            <div class="section-body">
              <cv-text-area
                :label="$t('settings.adminList')"
                v-model.trim="admin_users"
                :invalid-message="error.admin_users"
                :helper-text="$t('settings.Write_administrator_list')"
                :disabled="stillLoading"
                class="mg-bottom maxwidth"
                ref="admin_users"
              />
            </div>
          </cv-tile>
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.synchronization") }}</h3>
              <p>{{ $t("settings.synchronization_description") }}</p>
            </div>
            <div class="section-body">
              <div class="mg-bottom maxwidth">
                <NsToggle
                  value="activesync"
                  :label="$t('settings.activesync')"
                  v-model="isActivesyncEnabled"
                  :disabled="stillLoading"
                  :formItem="false"
                >
                  <template slot="text-left">{{
                    $t("settings.disabled")
                  }}</template>
                  <template slot="text-right">{{
                    $t("settings.enabled")
                  }}</template>
                </NsToggle>
                <div class="bx--form__helper-text">
                  {{ $t("settings.activesync_tips") }}
                </div>
              </div>
              <div class="mg-bottom maxwidth">
                <NsToggle
                  value="dav"
                  :label="$t('settings.dav')"
                  v-model="isDavEnabled"
                  :disabled="stillLoading"
                  :formItem="false"
                >
                  <template slot="text-left">{{
                    $t("settings.disabled")
                  }}</template>
                  <template slot="text-right">{{
                    $t("settings.enabled")
                  }}</template>
                </NsToggle>
                <div class="bx--form__helper-text">
                  {{ $t("settings.dav_tips") }}
                </div>
              </div>
            </div>
          </cv-tile>
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.performance") }}</h3>
              <p>{{ $t("settings.performance_description") }}</p>
            </div>
            <div class="section-body">
              <div class="mg-bottom">
                <!-- the slider cuts a value over its max: the key restarts it when the max changes -->
                <NsSlider
                  :label="$t('settings.workers_count')"
                  min="3"
                  :max="String(workersMax)"
                  step="1"
                  minLabel=""
                  maxLabel=""
                  v-model="workers_count"
                  :key="'workers_count-' + workersMax"
                  :disabled="stillLoading"
                  ref="workers_count"
                />
                <div class="bx--form__helper-text">
                  {{ $t("settings.workers_count_tips") }}
                </div>
              </div>
            </div>
          </cv-tile>
          <!-- Sticky stops at its parent: keep the bar a child of the form -->
          <div ref="saveBar" class="save-bar">
            <NsInlineNotification
              v-if="isSaveRefused"
              kind="error"
              :title="$t('error.validation_error')"
              :description="refusedFields.join(', ')"
              :showCloseButton="false"
              class="save-error"
            />
            <NsInlineNotification
              v-if="error.configureModule"
              kind="error"
              :title="$t('action.configure-module')"
              :description="error.configureModule"
              :showCloseButton="false"
              class="save-error"
            />
            <NsButton
              kind="primary"
              :icon="Save20"
              :loading="loading.configureModule"
              :disabled="stillLoading || !isConfigLoaded"
              >{{ $t("settings.save") }}</NsButton
            >
          </div>
        </cv-form>
      </cv-column>
    </cv-row>
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";

// The fields of the page, in order, with their label
const FIELD_LABELS = {
  host: "settings.SOGo_fqdn",
  lets_encrypt: "apps_lets_encrypt.request_https_certificate",
  mail_server: "settings.mail_server_fqdn",
  auxiliary_account: "settings.auxiliary_account",
  admin_users: "settings.adminList",
  activesync: "settings.activesync",
  dav: "settings.dav",
  workers_count: "settings.workers_count",
};
// The fields that can show a message of their own
const FIELDS_WITH_ERROR = ["host", "mail_server", "admin_users"];

export default {
  name: "Settings",
  mixins: [
    TaskService,
    IconService,
    UtilService,
    QueryParamService,
    PageTitleService,
  ],
  pageTitle() {
    return this.$t("settings.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "settings",
      },
      status: {},
      validationErrorDetails: [],
      urlCheckInterval: null,
      isConfigLoaded: false,
      isSaveRefused: false,
      refusedFields: [],
      pointerPress: false,
      host: "",
      isLetsEncryptEnabled: false,
      isLetsEncryptCurrentlyEnabled: false,
      isActivesyncEnabled: true,
      isDavEnabled: true,
      isAuxiliaryAccountEnabled: true,
      mail_server: "",
      mail_domain: "",
      admin_users: "",
      workers_count: "3",
      workersMax: 100,
      mail_server_URL: [],
      user_domains_list: [],
      loading: {
        getConfiguration: false,
        configureModule: false,
        getStatus: false,
      },
      error: {
        getConfiguration: "",
        configureModule: "",
        getStatus: "",
        host: "",
        mail_server: "",
        admin_users: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    stillLoading() {
      // Not getStatus: a disabled NsSlider drops the value set by the configuration
      return this.loading.getConfiguration || this.loading.configureModule;
    },
  },
  created() {
    this.getConfiguration();
    this.getStatus();
  },
  beforeRouteEnter(to, from, next) {
    next((vm) => {
      vm.watchQueryData(vm);
      vm.urlCheckInterval = vm.initUrlBindingForApp(vm, vm.q.page);
    });
  },
  beforeRouteLeave(to, from, next) {
    clearInterval(this.urlCheckInterval);
    next();
  },
  methods: {
    goToCertificates() {
      this.core.$router.push("/settings/tls-certificates");
    },
    async getStatus() {
      this.loading.getStatus = true;
      this.error.getStatus = "";
      const taskAction = "get-status";
      const eventId = this.getUuid();
      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getStatusAborted
      );
      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getStatusCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getStatus = this.getErrorMessage(err);
        this.loading.getStatus = false;
        return;
      }
    },
    getStatusAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getStatus = this.$t("error.generic_error");
      this.loading.getStatus = false;
    },
    getStatusCompleted(taskContext, taskResult) {
      this.status = taskResult.output;
      this.loading.getStatus = false;
    },
    async getConfiguration() {
      this.loading.getConfiguration = true;
      this.isConfigLoaded = false;
      this.error.getConfiguration = "";
      const taskAction = "get-configuration";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getConfigurationAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getConfigurationCompleted
      );

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getConfiguration = this.getErrorMessage(err);
        this.loading.getConfiguration = false;
        return;
      }
    },
    getConfigurationAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getConfiguration = this.$t("error.generic_error");
      this.loading.getConfiguration = false;
    },
    getConfigurationCompleted(taskContext, taskResult) {
      const config = taskResult.output;
      this.host = config.host;
      this.isLetsEncryptEnabled = config.lets_encrypt;
      this.isLetsEncryptCurrentlyEnabled = config.lets_encrypt;
      this.isActivesyncEnabled = config.activesync;
      this.isDavEnabled = config.dav;
      this.admin_users = config.admin_users.split(",").join("\n");
      // The API accepts more workers than the slider offers
      this.workersMax = Math.max(100, Number(config.workers_count) || 0);
      this.workers_count = config.workers_count.toString();
      this.isAuxiliaryAccountEnabled = config.auxiliary_account;

      // force to reload mail_server value after dom update
      this.$nextTick(() => {
        const mail_server_tmp = config.mail_server;
        const mail_domain_tmp = config.mail_domain;
        if (mail_server_tmp && mail_domain_tmp) {
          this.mail_server = mail_server_tmp + "," + mail_domain_tmp;
        } else {
          this.mail_server = "";
        }
        // if mail_server_URL is empty, set default value
        if (this.mail_server_URL.length === 0) {
          // we want to avoid to save the form, there is no users set in the mail domain
          this.mail_server = "";
        }
      });

      this.mail_server_URL = config.mail_server_URL;
      this.user_domains_list = config.user_domains_list;
      this.isConfigLoaded = true;
      this.loading.getConfiguration = false;
      // A reload after a save must not jump back to the top of the page
      if (!config.host) {
        this.focusElement("host");
      }
    },
    isValidUser(user) {
      // test if user is valid login
      const re = /^[a-zA-Z0-9._-]+$/;
      return re.test(user);
    },
    validateConfigureModule() {
      this.clearErrors(this);
      this.validationErrorDetails = [];
      this.isSaveRefused = false;
      this.refusedFields = [];
      const refused = [];

      if (!this.host) {
        this.error.host = "common.required";
        refused.push("host");
      }
      if (!this.mail_server) {
        this.error.mail_server = "common.required";
        refused.push("mail_server");
      }
      if (this.admin_users) {
        const invalidUser = this.admin_users
          .split("\n")
          .find((user) => !this.isValidUser(user));
        if (invalidUser !== undefined) {
          // Already translated: the message holds the user name
          this.error.admin_users = this.$t("settings.invalid_user", {
            user: invalidUser,
          });
          refused.push("admin_users");
        }
      }
      if (!refused.length) {
        return true;
      }
      this.showRefusedFields(refused);
      return false;
    },
    configureModuleValidationFailed(validationErrors) {
      this.loading.configureModule = false;
      const refused = [];
      const others = [];
      for (const validationError of validationErrors) {
        if (validationError.details) {
          // Only the certificate request has details, shown under its switch
          this.validationErrorDetails = validationError.details
            .split("\n")
            .filter((detail) => detail.trim() !== "");
          refused.push("lets_encrypt");
          continue;
        }
        // The backend calls the host "hostname" when another application uses it
        const param =
          validationError.parameter === "hostname"
            ? "host"
            : validationError.parameter;
        let message = "settings." + validationError.error;
        if (!this.$te(message)) {
          message = "error.validation_error";
        }
        if (FIELDS_WITH_ERROR.includes(param)) {
          // error.admin_users holds a text, the others a key
          this.error[param] =
            param === "admin_users" ? this.$t(message) : message;
          refused.push(param);
        } else if (FIELD_LABELS[param]) {
          others.push(`${this.fieldLabel(param)}: ${this.$t(message)}`);
        } else {
          others.push(this.$t(message));
        }
      }
      this.showRefusedFields(refused, others);
    },
    fieldLabel(name) {
      const key = FIELD_LABELS[name];
      return name === "lets_encrypt" ? this.core.$t(key) : this.$t(key);
    },
    // Name the refused fields in the bar: they can be out of the screen
    showRefusedFields(names, others = []) {
      const refused = Object.keys(FIELD_LABELS).filter((name) =>
        names.includes(name)
      );
      this.isSaveRefused = true;
      this.refusedFields = refused.map(this.fieldLabel).concat(others);
      if (refused.length) {
        this.goToField(refused[0]);
      }
    },
    goToField(name) {
      // Not nextTick: some components render their message one update later
      setTimeout(() => {
        if (name === "lets_encrypt") {
          this.$refs.certificateError.$el.scrollIntoView({ block: "center" });
        } else {
          const component = this.$refs[name];
          component.focus();
          if (component.$el.contains(document.activeElement)) {
            // An already focused field gets no focus event
            this.showAboveSaveBar(document.activeElement);
          } else {
            // A locked field cannot take the focus
            component.$el.scrollIntoView({ block: "center" });
          }
        }
      });
    },
    // The focus of a press comes in the same task as its mouse down
    markPointerPress(event) {
      // A tap on Save must not stop the scroll to the refused field
      if (this.$refs.saveBar.contains(event.target)) {
        return;
      }
      this.pointerPress = true;
      setTimeout(() => {
        this.pointerPress = false;
      }, 0);
    },
    // The browser takes a field under the bar as visible and does not scroll to it.
    // A press must not scroll: the page would move before the release and the click would be lost
    keepFocusClear(event) {
      const bar = this.$refs.saveBar;
      if (this.pointerPress || !bar || bar.contains(event.target)) {
        return;
      }
      this.showAboveSaveBar(event.target);
    },
    showAboveSaveBar(field) {
      // The error text under the field needs about 4rem
      const bottom = field.getBoundingClientRect().bottom + 64;
      if (bottom <= this.$refs.saveBar.getBoundingClientRect().top) {
        return;
      }
      // Unlike the focus itself, this honours scroll-margin-bottom
      field.scrollIntoView({ block: "nearest" });
      // A field taller than the free space keeps its top in view
      if (field.getBoundingClientRect().top < 0) {
        field.scrollIntoView({ block: "start" });
      }
    },
    async configureModule() {
      // Without the configuration a save would write the default values
      if (!this.isConfigLoaded || !this.validateConfigureModule()) {
        return;
      }

      this.loading.configureModule = true;
      const taskAction = "configure-module";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.configureModuleAborted
      );

      // register to task validation
      this.core.$root.$once(
        `${taskAction}-validation-failed-${eventId}`,
        this.configureModuleValidationFailed
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.configureModuleCompleted
      );
      const tmparray = this.mail_server.split(",");
      const mail_server_tmp = tmparray[0];
      const mail_domain_tmp = tmparray[1];
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data: {
            host: this.host,
            lets_encrypt: this.isLetsEncryptEnabled,
            activesync: this.isActivesyncEnabled,
            dav: this.isDavEnabled,
            mail_server: mail_server_tmp,
            mail_domain: mail_domain_tmp,
            admin_users: this.admin_users
              .split("\n")
              .join(",")
              .toLowerCase()
              .trim(),
            workers_count: this.workers_count.toString(),
            auxiliary_account: this.isAuxiliaryAccountEnabled,
          },
          extra: {
            title: this.$t("settings.instance_configuration", {
              instance: this.instanceName,
            }),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.configureModule = this.getErrorMessage(err);
        this.loading.configureModule = false;
        return;
      }
    },
    configureModuleAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.configureModule = this.$t("error.generic_error");
      this.loading.configureModule = false;
    },
    configureModuleCompleted() {
      this.loading.configureModule = false;

      // reload configuration
      this.getConfiguration();
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";
.mg-bottom {
  margin-bottom: $spacing-06;
}

.maxwidth {
  max-width: 38rem;
}

.settings-form {
  margin-bottom: 0;
}

.settings-section {
  display: flex;
  gap: $spacing-09;
  margin-bottom: $spacing-07;
  padding: $spacing-07;
}

.section-intro {
  // Same width in every tile: a long title wraps instead of widening the column
  flex: 0 0 15rem;
  min-width: 0;
  overflow-wrap: break-word;
  hyphens: auto;

  h3 {
    margin-bottom: $spacing-03;
  }

  p {
    color: $text-02;
  }
}

.section-body {
  flex: 1 1 0;
  min-width: 0;
}

// Sticky stops at its parent, so the bar is a direct child of the form
.save-bar {
  position: sticky;
  bottom: 0;
  // over the slider thumbs (3), under the tooltips (6000) and list menus (9100)
  z-index: 10;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: flex-end;
  gap: $spacing-05;
  padding: $spacing-05 $spacing-07;
  background-color: $ui-02;
  border-top: 1px solid $ui-03;
}

.save-bar .save-error {
  flex: 1 1 20rem;
  max-width: none;
  // The notification style has a bottom margin of its own
  margin: 0;
}

// Carbon gives a notification 18rem at least: too wide for a phone
.settings-form ::v-deep .bx--inline-notification {
  min-width: 0;
}

// Without it the browser sees a field under the bar as visible and does not scroll
.settings-form ::v-deep * {
  scroll-margin-bottom: 10rem;
}

// The bar is higher on a phone while the error shows
.settings-form.save-failed ::v-deep * {
  scroll-margin-bottom: 17rem;
}

.settings-form .save-bar ::v-deep * {
  scroll-margin-bottom: 0;
}

@media (max-width: 55.98rem) {
  .settings-section {
    gap: $spacing-07;
    padding: $spacing-06;
  }

  .section-intro {
    flex-basis: 10rem;
  }
}

@media (max-width: 41.98rem) {
  .settings-section {
    flex-direction: column;
    gap: $spacing-05;
    padding: $spacing-05;
  }

  .section-intro,
  .section-body {
    flex: none;
  }

  .save-bar {
    padding: $spacing-05;
  }
}
</style>
