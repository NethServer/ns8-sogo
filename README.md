# ns8-sogo

This module installs the SOGo groupware: https://www.sogo.nu/

## Install

Instantiate the module with:

    add-module ghcr.io/nethserver/sogo:latest 1

The output of the command will return the instance name.
Output example:

    {"module_id": "sogo1", "image_name": "sogo", "image_url": "ghcr.io/nethserver/sogo:latest"}

## Get the configuration
You can retrieve the configuration with:

    api-cli run get-configuration --agent module/sogo1

## Configure

Let's assume that the SOGo instance is named `sogo1`.


Launch `configure-module`, by setting the following parameters:
- `host`: a fully qualified domain name for the application
- `lets_encrypt`: enable or disable Let's Encrypt certificate (true/false)
- `mail_server`: the module UUID of the mail server (only on NS8), for example `24c52316-5af5-4b4d-8b0f-734f9ee9c1d9`
- `mail_domain`: the mail domain used for user IMAP login and SOGo user identifier. It must correspond to a valid mail domain handled by `mail_server` where user names are valid mail addresses too
- `admin_users`: the administrators of SOGo, as a comma-separated list (user1,user2)
- `workers_count`: the number of workers for SOGo; you need to adapt it to the number of users
- `auxiliary_account`: allow users to set other email accounts inside the SOGo webmail (boolean)
- `activesync`: enable the ActiveSync protocol (boolean)
- `dav`: enable the DAV protocols (CalDAV, CardDAV) (boolean)

Example:

    api-cli run configure-module --agent module/sogo1 --data - <<EOF
    {
    "mail_server": "f38f9911-8341-452e-8941-d889385a59a8",
    "admin_users" : "Administrator",
    "mail_domain": "rocky9-pve4.org",
    "lets_encrypt": false,
    "host": "sogo3.rocky9-pve4.org",
    "workers_count": "3",
    "auxiliary_account": true,
    "activesync": true,
    "dav": true
    }
    EOF

The above command will:
- start and configure the SOGo instance
- configure a virtual host for Traefik to access the instance

## Manual configuration

Some settings are not available in the UI, you need to change them manually. Refer to the documentation: https://www.sogo.nu/files/docs/SOGoInstallationGuide.html

```
runagent -m sogo1
vim environment
```
Modify the settings, then restart SOGo: `systemctl restart --user sogo`

```
BACKUPTIME=#30 0
DRAFTSFOLDER=Drafts
SENTFOLDER=Sent
SESSIONDURATION=1440
SOGOACLSSENDEMAILNOTIFICATIONS=NO
SOGOAPPOINTMENTSENDEMAILNOTIFICATIONS=YES
SOGOENABLEEMAILALARMS=YES
SOGOFOLDERSSENDEMAILNOTIFICATIONS=NO
SOGOINTERNALSYNCINTERVAL=30
SOGOMAXIMUMPINGINTERVAL=3540
SOGOMAXIMUMSYNCINTERVAL=3540
SOGOMAXIMUMSYNCRESPONSESIZE=2048
SOGOMAXIMUMSYNCWINDOWSIZE=100
SXVMEMLIMIT=512
WOWATCHDOGREQUESTTIMEOUT=60
```

## Fine tuning

SOGo must be [tuned](https://sogo.nu/files/docs/SOGoInstallationGuide.html#_microsoft_enterprise_activesync_tuning) according to the number of users. Some settings can be tested.

Keep in mind to set one worker per active user for the ActiveSync connection. The [SXVMEMLIMIT](https://sogo.nu/files/docs/SOGoInstallationGuide.html#_general_preferences) setting can also be adjusted, between 25 MB and 45 MB per active user with the ActiveSync service.

## Custom configuration files

You can modify the configuration by adding new files to the folder `/home/sogo1/.config/state/templates`. If the files are present, they are used instead of the default ones, and they are included in the backup of the module.

- SOGo configuration: `templates/sogo.conf.local`
- Apache configuration: `templates/SOGo.conf.local`
- cron configuration: `templates/cron.conf.local`

```
runagent -m sogo1
# copy the relevant files (copy and edit only the files you need)
cp ../templates/sogo.conf templates/sogo.conf.local 
cp ../templates/SOGo.conf templates/SOGo.conf.local 
cp ../templates/cron.conf templates/cron.conf.local 
# edit the files
vim templates/sogo.conf.local
vim templates/SOGo.conf.local
vim templates/cron.conf.local
# restart the service
systemctl restart --user sogo
```

A `.local` file replaces the default template, so it does not receive the fixes that come with a module update. After each update, compare it with the default one and copy the changes you need, then restart the service:

    runagent -m sogo1 diff ../templates/sogo.conf templates/sogo.conf.local
    runagent -m sogo1 diff ../templates/SOGo.conf templates/SOGo.conf.local
    runagent -m sogo1 diff ../templates/cron.conf templates/cron.conf.local


## Backup database

You can enable a daily backup of the address books and calendars of each user. Backups older than 31 days are removed. The syntax is the one of cron: in the example, the backup runs each day at 00:30, in the time zone set by `TIMEZONE` in the `environment` file (the one of the node by default). The backup is disabled by default.

```
- BACKUPTIME=#30 0
+ BACKUPTIME=30 0
```

Each backup is a directory named `sogo-<date>_<time>` in `/etc/sogo/backups` inside the container, with one file per user. On the node it is `/home/sogo1/.config/state/backups`.

You can restore the data with `sogo-tool restore`. Replace `sogo1` with the module instance, `jdoe` with the SOGo login name and the directory with the backup to use.

List the backups, then the folders saved for a user:

    runagent -m sogo1 podman exec sogo-app ls /etc/sogo/backups
    runagent -m sogo1 podman exec sogo-app /usr/sbin/sogo-tool restore -l /etc/sogo/backups/sogo-2026-12-31_0030 jdoe

Restore the missing items of one folder, or of all folders:

    runagent -m sogo1 podman exec sogo-app /usr/sbin/sogo-tool restore -f Calendar/personal /etc/sogo/backups/sogo-2026-12-31_0030 jdoe
    runagent -m sogo1 podman exec sogo-app /usr/sbin/sogo-tool restore -f ALL /etc/sogo/backups/sogo-2026-12-31_0030 jdoe

`-f` keeps the items that still exist. `-F` deletes the folder first, so anything added since the backup is lost.

The tool restores one user at a time. Do not add `-u sogo` here, only root can read the backups.

## Reset two-factor authentication (TOTP)

If a user enabled 2FA in SOGo and lost access to their authenticator app, an admin can disable it with `sogo-tool`. Replace `sogo1` with the module instance and `jdoe` with the SOGo login name.

Check the current value:

    runagent -m sogo1 podman exec -u sogo sogo-app /usr/sbin/sogo-tool user-preferences get defaults jdoe SOGoTOTPEnabled

It should return `SOGoTOTPEnabled: 1`. If the key is not found, the identifier is wrong, try the email address instead. The `set` command below does not complain about a wrong identifier, so always run `get` first.

Disable 2FA:

    runagent -m sogo1 podman exec -u sogo sogo-app /usr/sbin/sogo-tool user-preferences set defaults jdoe SOGoTOTPEnabled '{"SOGoTOTPEnabled":0}'

Run `get` again, it should return 0. The user can now log in with the password only. If they enable 2FA again in Preferences > General, SOGo generates a new secret and they must scan a new QR code.

Both commands print GNUstep and LDAP warnings, they are harmless.

## Customizing theme and logo

The files for the theme `custom_theme.js` and the logo `logo-full.svg` to customize the SOGo instance `sogo1` need to be located in `/home/sogo1/.config/state` and owned by user `sogo1`.

Here is an example of a `custom_theme.js`:

```
(function() {
    'use strict';

    angular.module('SOGo.Common')
      .config(configure)

    /**
     * @ngInject
     */
    configure.$inject = ['$mdThemingProvider'];
    function configure($mdThemingProvider) {
      var blueMap = $mdThemingProvider.extendPalette('indigo', {
        '200': '#3e4044',
        '300': '#292b30',
        '1000': '#4C566A',
        '50': '#313131',
        'A100': '#444444',
        '500': '#00558c',
        'contrastDefaultColor': 'light',
        'contrastLightColors': '50 100 200 300 400 500 600 A100 A200 A400 A700',
        'contrastStrongLightColors': '700 800 900 A700'
      });
      $mdThemingProvider.definePalette('frost-grey', blueMap);

      $mdThemingProvider.theme('default')
        .primaryPalette('indigo', {
          'default': '400',
          'hue-1': '400',
          'hue-2': '600',
          'hue-3': 'A700'
        })
        .accentPalette('grey', {
          'default': '400',
          'hue-1': '300',
          'hue-2': '500',
          'hue-3': 'A700'
        })
        .backgroundPalette('grey');

      $mdThemingProvider.generateThemesOnDemand(false);
    }
  })();
```

The sogo-app service file needs to be edited to add the files as volumes:

    runagent -m sogo1 systemctl --user edit sogo-app

The following content needs to be written between the commented blocks to work. It's basically the `ExecStart` line from `/home/sogo1/.config/systemd/user/sogo-app.service` with 2 volumes added for the `custom_theme.js` and the `logo-full.svg`.
This way the original `ExecStart` directive is overridden.

```
### Editing /home/sogo2/.config/systemd/user/sogo-app.service.d/override.conf
### Anything between here and the comment below will become the new contents of the file

[Service]
ExecStart=
ExecStart=/usr/bin/podman run --conmon-pidfile %t/sogo-app.pid \
     --cidfile %t/sogo-app.ctr-id --cgroups=no-conmon \
     --pod-id-file %t/sogo.pod-id --replace -d --name  sogo-app \
     --env TZ=${TIMEZONE} \
     --volume ./config/sogo.conf:/etc/sogo/sogo.conf:Z \
     --volume ./config/cron-sogo:/etc/cron.d/cron-sogo:Z \
     --volume ./config/sieve.creds:/etc/sogo/sieve.creds:Z \
     --volume ./config/smtp.creds:/etc/sogo/smtp.creds:Z \
     --volume ./config/SOGo.conf:/etc/httpd/conf/extra/SOGo.conf:Z \
     --volume ./backups:/etc/sogo/backups:Z \
     --volume %S/state/custom_theme.js:/usr/lib/GNUstep/SOGo/WebServerResources/js/custom_theme.js:Z \
     --volume %S/state/logo-full.svg:/usr/lib/GNUstep/SOGo/WebServerResources/img/logo-full.svg:Z \
     ${SOGO_SERVER_IMAGE}

### Lines below this comment will be discarded
```    

Copy the original template to the templates directory to be able to customize it and to ensure it is included in the backup:

    runagent -m sogo1 cp ../templates/sogo.conf ./templates/sogo.conf.local

Edit `sogo.conf.local` to add the custom theme:

    runagent -m sogo1 nano templates/sogo.conf.local

Add the following line at the end before the closing bracket:

```
  SOGoUIAdditionalJSFiles = (js/custom_theme.js);
}
```

Restart the SOGo service to apply the changes:

    runagent -m sogo1 systemctl --user restart sogo

## Uninstall

To uninstall the instance:

    remove-module --no-preserve sogo1

## Testing

The tests run on each push, on throwaway virtual machines. To run them on your own test node, use the shared script of [ns8-github-actions](https://github.com/NethServer/ns8-github-actions) from the root of this repository. It needs Podman and root SSH access to the node. Do not use a production node, the tests install and remove modules.

    git clone https://github.com/NethServer/ns8-github-actions ../ns8-github-actions
    SSH_KEYFILE=~/.ssh/id_ecdsa ../ns8-github-actions/scripts/test-module.sh <NODE_ADDR> ghcr.io/nethserver/sogo:latest

The tests are made using [Robot Framework](https://robotframework.org/)

## UI translation

Translated with [Weblate](https://hosted.weblate.org/projects/ns8/).

To set up the translation process:

- add the [GitHub Weblate app](https://docs.weblate.org/en/latest/admin/continuous.html#github-setup) to your repository
- add your repository to [hosted.weblate.org](https://hosted.weblate.org) or ask a NethServer developer to add it to the ns8 Weblate project
