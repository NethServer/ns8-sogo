*** Settings ***
Library    SSHLibrary
Resource    api.resource
Resource    sogo.resource

*** Variables ***
${mail_domain}    domain.test
${smtp_url}    smtp://127.0.0.1:10587

*** Keywords ***
Inbox should list
    [Arguments]    ${subject}
    ${url} =    Sogo backend URL
    ${out}    ${err}    ${rc} =    Execute Command
    ...    bash /tmp/sogo-inbox.sh ${url} ${dav_user} '${dav_password}'
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    ${err}
    Should Contain    ${out}    ${subject}

ActiveSync folder list should return
    [Arguments]    ${path}    ${status}
    ${url} =    Sogo backend URL
    # The body is a FolderSync command with the sync key 0.
    ${out} =    Execute Command
    ...    printf '\\x03\\x01\\x6a\\x00\\x00\\x07\\x56\\x52\\x03\\x30\\x00\\x01\\x01' | curl -s -o /dev/null -w '\%{http_code}' -u ${dav_user}:'${dav_password}' -H 'MS-ASProtocolVersion: 14.1' -H 'Content-Type: application/vnd.ms-sync.wbxml' --data-binary @- '${url}${path}?Cmd=FolderSync&User=${dav_user}&DeviceId=robot1234&DeviceType=robot'
    Should Be Equal    ${out}    ${status}    ${path}

*** Test Cases ***
Log in to the web interface
    ${url} =    Sogo backend URL
    ${out}    ${err}    ${rc} =    Execute Command
    ...    curl -sS -f -H 'Content-Type: application/json' -d '{"userName":"${dav_user}","password":"${dav_password}"}' ${url}/SOGo/connect
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    ${err}
    Should Contain    ${out}    "username"

A wrong password is refused by the web interface
    ${url} =    Sogo backend URL
    ${rc} =    Execute Command
    ...    curl -sS -f -o /dev/null -H 'Content-Type: application/json' -d '{"userName":"${dav_user}","password":"wrong"}' ${url}/SOGo/connect
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0

Save a contact
    ${stamp} =    Evaluate    time.time_ns()    modules=time
    Save contact    contact-${stamp}    Contact ${stamp}
    Contact should exist    contact-${stamp}    Contact ${stamp}

Read the inbox through the web interface
    ${stamp} =    Evaluate    time.time_ns()    modules=time
    ${subject} =    Set Variable    inbox-${stamp}
    ${out}    ${err}    ${rc} =    Execute Command
    ...    printf 'From: <u1@${mail_domain}>\\r\\nTo: <${dav_user}@${mail_domain}>\\r\\nSubject: ${subject}\\r\\nMessage-ID: <${subject}@${mail_domain}>\\r\\nDate: %s\\r\\n\\r\\nRead through SOGo.\\r\\n' "$(date -R)" | curl -s --url ${smtp_url} --mail-from u1@${mail_domain} --mail-rcpt ${dav_user}@${mail_domain} --upload-file -
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    ${err}
    Put File    ${CURDIR}/sogo-inbox.sh    /tmp/sogo-inbox.sh
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Inbox should list    ${subject}

ActiveSync answers
    ${url} =    Sogo backend URL
    # A device asks for the protocol versions with OPTIONS before any sync.
    ${out}    ${err}    ${rc} =    Execute Command
    ...    curl -sS -f -i -X OPTIONS -u ${dav_user}:'${dav_password}' '${url}/Microsoft-Server-ActiveSync?User=${dav_user}&DeviceId=robot1234&DeviceType=robot'
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    ${err}
    Should Contain    ${out}    MS-ASProtocolVersions    ignore_case=True

ActiveSync is closed on every path when it is disabled
    ActiveSync folder list should return    /Microsoft-Server-ActiveSync    200
    Restart sogo with    ACTIVESYNC    False
    ActiveSync folder list should return    /Microsoft-Server-ActiveSync    404
    ActiveSync folder list should return    /SOGo/Microsoft-Server-ActiveSync    403
    Sogo answers
    [Teardown]    Restart sogo with    ACTIVESYNC    True

The appointment notifications have their own setting
    ${previous} =    Module environment    SOGOAPPOINTMENTSENDEMAILNOTIFICATIONS
    Restart sogo with    SOGOAPPOINTMENTSENDEMAILNOTIFICATIONS    NO
    ${out} =    Execute Command    runagent -m ${sogo_module_id} cat config/sogo.conf
    Should Contain    ${out}    SOGoAppointmentSendEMailNotifications = NO;
    Should Contain    ${out}    SOGoEnableEMailAlarms = YES;
    [Teardown]    Restart sogo with    SOGOAPPOINTMENTSENDEMAILNOTIFICATIONS    ${previous}
