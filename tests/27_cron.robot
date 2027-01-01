*** Settings ***
Library    SSHLibrary
Resource    api.resource
Resource    sogo.resource

*** Variables ***
${creds}    /etc/sogo/sieve.creds

*** Keywords ***
Run in sogo-app
    [Arguments]    ${user}    ${command}
    ${out}    ${err}    ${rc} =    Execute Command
    ...    runagent -m ${sogo_module_id} podman exec -u ${user} sogo-app ${command}
    ...    return_rc=True    return_stderr=True
    RETURN    ${out}    ${err}    ${rc}

Run cron job
    [Arguments]    ${name}
    # Take the user from the crontab: a hardcoded one would hide a wrong user.
    ${line}    ${err}    ${rc} =    Run in sogo-app    root    grep -E '^[^#].*${name}' /etc/cron.d/cron-sogo
    Should Be Equal As Integers    ${rc}    0    no active cron job for ${name}
    ${fields} =    Evaluate    $line.split(None, 6)
    ${out}    ${err}    ${rc} =    Run in sogo-app    ${fields}[5]    ${fields}[6]
    Should Be Equal As Integers    ${rc}    0    ${name} failed as ${fields}[5]: ${out} ${err}

Set module variable
    [Arguments]    ${name}    ${value}
    ${out}    ${err}    ${rc} =    Execute Command
    ...    runagent -m ${sogo_module_id} python3 -c 'import agent; agent.set_env("${name}", "${value}")' && runagent -m ${sogo_module_id} systemctl --user restart sogo-app
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    ${err}

Restart sogo-app
    [Arguments]    ${prepare}
    ${out}    ${err}    ${rc} =    Execute Command
    ...    runagent -m ${sogo_module_id} sh -c '${prepare} && systemctl --user daemon-reload && systemctl --user restart sogo-app'
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    ${err}

Save event with an email alarm
    [Arguments]    ${uid}
    ${calendar} =    Calendar URL
    ${domain} =    Module environment    MAIL_DOMAIN
    # The alarm is due in one minute, then cron has to pick it up.
    # SOGo ignores an email alarm unless ATTENDEE is the address of the user.
    ${out}    ${err}    ${rc} =    Execute Command
    ...    printf 'BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\nPRODID:-//ns8-sogo//tests//EN\\r\\nBEGIN:VEVENT\\r\\nUID:${uid}\\r\\nDTSTAMP:20270101T000000Z\\r\\nDTSTART:%s\\r\\nDTEND:%s\\r\\nSUMMARY:${uid}\\r\\nBEGIN:VALARM\\r\\nACTION:EMAIL\\r\\nTRIGGER:-PT1M\\r\\nSUMMARY:${uid}\\r\\nDESCRIPTION:${uid}\\r\\nATTENDEE:mailto:${dav_user}@${domain}\\r\\nEND:VALARM\\r\\nEND:VEVENT\\r\\nEND:VCALENDAR\\r\\n' "$(date -u -d '+2 min' +%Y%m%dT%H%M%SZ)" "$(date -u -d '+1 hour' +%Y%m%dT%H%M%SZ)" | curl -sS -f -u ${dav_user}:'${dav_password}' -X PUT -H 'Content-Type: text/calendar; charset=utf-8' --data-binary @- ${calendar}/${uid}.ics
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    ${err}

A backup should exist
    # The crontab is written again at each start, so only this run is newer.
    ${out}    ${err}    ${rc} =    Run in sogo-app    root
    ...    find /etc/sogo/backups -name ${dav_user} -newer /etc/cron.d/cron-sogo
    Should Contain    ${out}    /${dav_user}

Vacation enabled should be
    [Arguments]    ${expected}
    ${out}    ${err}    ${rc} =    Run in sogo-app    root
    ...    sogo-tool user-preferences get defaults ${dav_user} Vacation
    Should Match Regexp    ${out}${err}    "?enabled"?\\s*[:=]\\s*"?${expected}

*** Test Cases ***
The crontab is not writable by the group with a 0002 umask
    ${dropin} =    Set Variable    $XDG_RUNTIME_DIR/systemd/user/sogo-app.service.d
    Restart sogo-app    mkdir -p ${dropin} && printf "[Service]\\nUMask=0002\\n" > ${dropin}/umask.conf
    # sogo.conf follows the umask: it proves that the umask is in use.
    ${mode}    ${err}    ${rc} =    Run in sogo-app    root    stat -c %a /etc/sogo/sogo.conf
    Should Be Equal    ${mode}    664
    ${mode}    ${err}    ${rc} =    Run in sogo-app    root    stat -c %a /etc/cron.d/cron-sogo
    Should Be Equal    ${mode}    644    cron ignores this crontab
    [Teardown]    Restart sogo-app    rm -rf ${dropin}

The backup job saves the user data
    ${previous} =    Module environment    BACKUPTIME
    Set module variable    BACKUPTIME    30 0
    Run cron job    sogo-backup.sh
    A backup should exist
    [Teardown]    Set module variable    BACKUPTIME    ${previous}

The vacation job disables an expired vacation
    ${out}    ${err}    ${rc} =    Run in sogo-app    root
    ...    sogo-tool user-preferences set defaults ${dav_user} -p ${creds} Vacation '{"Vacation":{"enabled":1,"autoReplyText":"away","autoReplyEmailAddresses":["${dav_user}@domain.test"],"daysBetweenResponse":7,"endDateEnabled":1,"endDate":1577836800}}'
    Should Be Equal As Integers    ${rc}    0    ${out} ${err}
    Vacation enabled should be    1
    Run cron job    update-autoreply
    Vacation enabled should be    0

Cron sends the email alarm of an event
    ${stamp} =    Evaluate    time.time_ns()    modules=time
    Save event with an email alarm    alarm-${stamp}
    Wait Until Keyword Succeeds    200 seconds    5 seconds    Inbox should list    alarm-${stamp}

Cron runs the backup in the time zone of the module
    ${timezone} =    Module environment    TIMEZONE
    ${backup_time} =    Module environment    BACKUPTIME
    # The node may be in UTC: use a zone that no other one can be mistaken for.
    Set module variable    TIMEZONE    Asia/Kolkata
    ${due} =    Execute Command    TZ=Asia/Kolkata date -d '+2 min' '+%M %H'
    Set module variable    BACKUPTIME    ${due}
    Wait Until Keyword Succeeds    180 seconds    5 seconds    A backup should exist
    [Teardown]    Run Keywords
    ...    Set module variable    TIMEZONE    ${timezone}    AND
    ...    Set module variable    BACKUPTIME    ${backup_time}

The sogo user cannot read the mail master password
    FOR    ${file}    IN    ${creds}    /etc/sogo/smtp.creds
        ${out}    ${err}    ${rc} =    Run in sogo-app    sogo    test -r ${file}
        Should Be Equal As Integers    ${rc}    1    ${file} ${err}
    END
