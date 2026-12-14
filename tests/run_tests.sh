#!/bin/sh
# Unit tests for the re-authentication functions in sync-icloud.sh.
# Run from the repository root: sh tests/run_tests.sh
# Requires GNU/busybox date. On macOS, run it in the image instead:
#   docker run --rm -v "$PWD:/src" -w /src alpine:latest sh tests/run_tests.sh

script_under_test="./sync-icloud.sh"
tests_run=0
tests_failed=0

# Echo a single function's source. Relies on the file's convention of a bare
# "name()" line and a closing brace in column 1.
extract_function()
{
   awk -v fn="${1}()" '
      $0 == fn { capture = 1 }
      capture { print }
      capture && $0 == "}" { exit }
   ' "${script_under_test}"
}

assert_equals()
{
   tests_run=$((tests_run + 1))
   if [ "${2}" = "${3}" ]
   then
      printf 'ok   %s\n' "${1}"
   else
      tests_failed=$((tests_failed + 1))
      printf 'FAIL %s\n     expected: %s\n     actual:   %s\n' "${1}" "${3}" "${2}"
   fi
}

assert_contains()
{
   tests_run=$((tests_run + 1))
   case "${2}" in
      *"${3}"*) printf 'ok   %s\n' "${1}" ;;
      *)
         tests_failed=$((tests_failed + 1))
         printf 'FAIL %s\n     expected to contain: %s\n     actual:              %s\n' "${1}" "${3}" "${2}"
         ;;
   esac
}

assert_not_contains()
{
   tests_run=$((tests_run + 1))
   case "${2}" in
      *"${3}"*)
         tests_failed=$((tests_failed + 1))
         printf 'FAIL %s\n     should not contain: %s\n     actual:             %s\n' "${1}" "${3}" "${2}"
         ;;
      *) printf 'ok   %s\n' "${1}" ;;
   esac
}

##### command_line_builder ######

eval "$(extract_function shell_quote)"
eval "$(extract_function command_line_builder)"
quoted_apostrophe="$(shell_quote "Owner's photos")"
assert_equals "shell_quote: preserves apostrophes" \
   "$(eval "printf '%s' ${quoted_apostrophe}")" \
   "Owner's photos"
log_error() { printf '%s\n' "${1}"; }
log_warning() { :; }
log_debug() { :; }
download_path="/downloads"
auth_domain="com"
apple_id="person@example.com"
photo_size="original"
set_exif_datetime="false"
keep_unicode="false"
live_photo_mov_filename_policy="suffix"
align_raw="as-is"
file_match_policy="name-size-dedup-with-suffix"
auto_delete="false"
delete_after_download="false"
keep_icloud_recent_only="false"
keep_icloud_recent_days=""
xmp_sidecar="false"
xmp_sidecar_only="false"
skip_live_photos="false"
live_photo_size="original"
skip_videos="false"
skip_screenshots="false"
exclude_filename='IMG_12*.JPG,My photo.JPG'
temp_suffix='.download'
live_photo_directory='/downloads/Live Photos'
screenshot_directory='/downloads/Screenshots'
video_directory='/downloads/Videos'
folder_structure='{:%Y/%m/%d}'
photo_album=""
photo_library=""
until_found=""
recent_only=""
skip_created_after=""
skip_created_before=""
command_line_builder
assert_contains "command_line_builder: preserves filename glob patterns" \
   "${command_line}" "--exclude-filename 'IMG_12*.JPG'"
assert_contains "command_line_builder: accepts multiple filename patterns" \
   "${command_line}" "--exclude-filename 'My photo.JPG'"
assert_contains "command_line_builder: quotes temporary suffix" \
   "${command_line}" "--temp-suffix '.download'"
assert_contains "command_line_builder: quotes Live Photo output path" \
   "${command_line}" "--live-photo-directory '/downloads/Live Photos'"
assert_contains "command_line_builder: quotes screenshot output path" \
   "${command_line}" "--screenshot-directory '/downloads/Screenshots'"
assert_contains "command_line_builder: quotes video output path" \
   "${command_line}" "--video-directory '/downloads/Videos'"

live_photo_size="adjusted"
command_line_builder
assert_contains "command_line_builder: accepts adjusted Live Photo videos" \
   "${command_line}" "--live-photo-size adjusted"
live_photo_size="original"

screenshot_directory=""
skip_screenshots="true"
command_line_builder
assert_contains "command_line_builder: passes screenshot filtering" \
   "${command_line}" "--skip-screenshots"

xmp_sidecar_only="true"
skip_screenshots="false"
exclude_filename=""
temp_suffix=".part"
command_line_builder
assert_contains "command_line_builder: enables XMP-only mode" \
   "${command_line}" "--xmp-sidecar-only"
xmp_sidecar_only="false"
skip_screenshots="false"
live_photo_directory=""
screenshot_directory=""
video_directory=""

##### generate_cookie #####

eval "$(extract_function generate_cookie)"
cookie_file="icloudpd_test_mfa_cookie_$$"
auth_domain="com"
apple_id="person@example.com"
authentication_type="MFA"
run_as()
{
   printf '%s' "${1}" > /tmp/icloudpd_test_auth_command
   printf 'X-APPLE-WEBAUTH-HSA-TRUST' > "/config/${cookie_file}"
}
log_info() { :; }
log_error() { :; }

mfa_no_auto_push="true"
generate_cookie
assert_contains "generate_cookie: disables automatic MFA push when configured" \
   "$(cat /tmp/icloudpd_test_auth_command)" "--mfa-no-auto-push"

mfa_no_auto_push="false"
generate_cookie
assert_not_contains "generate_cookie: leaves automatic MFA push enabled by default" \
   "$(cat /tmp/icloudpd_test_auth_command)" "--mfa-no-auto-push"

rm -f "/config/${cookie_file}" "/config/${cookie_file}.bak" "/tmp/icloudpd_test_auth_command"

##### reauth_instructions #####

eval "$(extract_function reauth_instructions)"

(
   notification_type="telegram"; telegram_polling="true"; user="Josh"; icloud_china="false"
   printf '%s' "$(reauth_instructions)"
) > /tmp/icloudpd_test_out
assert_equals "reauth_instructions: telegram polling names the reply" \
   "$(cat /tmp/icloudpd_test_out)" \
   "To re-authenticate now, reply to this chat with: Josh auth"

(
   notification_type="telegram"; telegram_polling="false"; user="Josh"; icloud_china="false"
   printf '%s' "$(reauth_instructions)"
) > /tmp/icloudpd_test_out
assert_equals "reauth_instructions: telegram without polling gives the exec command" \
   "$(cat /tmp/icloudpd_test_out)" \
   "To re-authenticate now, run: docker exec -it <container name> reauth.sh"

(
   notification_type="pushover"; telegram_polling="true"; user="Josh"; icloud_china="false"
   printf '%s' "$(reauth_instructions)"
) > /tmp/icloudpd_test_out
assert_equals "reauth_instructions: non-telegram gives the exec command" \
   "$(cat /tmp/icloudpd_test_out)" \
   "To re-authenticate now, run: docker exec -it <container name> reauth.sh"

(
   notification_type="telegram"; telegram_polling="true"; user="Josh"; icloud_china="true"
   printf '%s' "$(reauth_instructions)"
) > /tmp/icloudpd_test_out
assert_equals "reauth_instructions: china variant names the reply" \
   "$(cat /tmp/icloudpd_test_out)" \
   "如需立即重新验证，请在此对话中回复：Josh auth"

rm -f /tmp/icloudpd_test_out

##### require_reauthentication / clear_reauthentication_hold #####

eval "$(extract_function require_reauthentication)"
eval "$(extract_function clear_reauthentication_hold)"

log_error() { :; }
log_info() { :; }
log_debug() { :; }
send_notification() { echo "notified:${1}" >> "${notifications_sent}"; }

reauth_marker_file="/tmp/icloudpd_test_marker"
notifications_sent="/tmp/icloudpd_test_notifications"
rm -f "${reauth_marker_file}" "${notifications_sent}"
: > "${notifications_sent}"

# The default path must survive: an earlier version assigned it inside a
# command substitution, so the assignment was lost in the subshell.
(
   unset reauth_marker_file
   require_reauthentication "Default path check" >/dev/null 2>&1
   printf '%s' "${reauth_marker_file}"
) > /tmp/icloudpd_test_default
assert_equals "require_reauthentication: defaults the marker path in this shell" \
   "$(cat /tmp/icloudpd_test_default)" \
   "/tmp/icloudpd/awaiting_reauthentication"
rm -f /tmp/icloudpd_test_default /tmp/icloudpd/awaiting_reauthentication

require_reauthentication "Cookie expired at: yesterday"
assert_equals "require_reauthentication: writes the marker" \
   "$(cat "${reauth_marker_file}")" \
   "Cookie expired at: yesterday"
assert_equals "require_reauthentication: sets the state variable" \
   "${authentication_required}" \
   "Cookie expired at: yesterday"

require_reauthentication "Cookie expired at: yesterday"
assert_equals "require_reauthentication: is idempotent" \
   "$(wc -l < "${reauth_marker_file}" | tr -d ' ')" \
   "1"

clear_reauthentication_hold
assert_equals "clear_reauthentication_hold: removes the marker" \
   "$([ -f "${reauth_marker_file}" ] && echo present || echo absent)" \
   "absent"
assert_equals "clear_reauthentication_hold: clears the state variable" \
   "${authentication_required:-empty}" \
   "empty"
assert_equals "clear_reauthentication_hold: notifies once on recovery" \
   "$(cat "${notifications_sent}")" \
   "notified:startup"

: > "${notifications_sent}"
clear_reauthentication_hold
assert_equals "clear_reauthentication_hold: silent when not holding" \
   "$(cat "${notifications_sent}")" \
   ""

rm -f "${reauth_marker_file}" "${notifications_sent}"

##### reauthentication_reminder #####

eval "$(extract_function reauthentication_reminder)"

log_warning() { :; }
send_notification() { printf '%s|%s\n' "${1}" "${4}" >> "${notifications_sent}"; }

notifications_sent="/tmp/icloudpd_test_notifications"
: > "${notifications_sent}"
apple_id="someone@example.com"
icloud_china="false"
notification_type="telegram"
telegram_polling="true"
user="Josh"
download_interval=86400
unset reauth_notification_interval next_reauth_notification_time
authentication_required="Cookie expired at: yesterday"

reauthentication_reminder
assert_equals "reauthentication_reminder: sends on the first pass" \
   "$(wc -l < "${notifications_sent}" | tr -d ' ')" \
   "1"
assert_equals "reauthentication_reminder: classified as cookie expired" \
   "$(cut -d'|' -f1 < "${notifications_sent}")" \
   "cookie expired"
assert_equals "reauthentication_reminder: message carries reason and instructions" \
   "$(cut -d'|' -f2 < "${notifications_sent}")" \
   "Authentication required for Apple ID: someone@example.com - Cookie expired at: yesterday. Downloads are paused until this is resolved. To re-authenticate now, reply to this chat with: Josh auth"

reauthentication_reminder
assert_equals "reauthentication_reminder: throttled on the next pass" \
   "$(wc -l < "${notifications_sent}" | tr -d ' ')" \
   "1"

next_reauth_notification_time=1
reauthentication_reminder
assert_equals "reauthentication_reminder: sends again once the interval has passed" \
   "$(wc -l < "${notifications_sent}" | tr -d ' ')" \
   "2"

reauth_notification_interval=3600
next_reauth_notification_time=1
reauthentication_reminder
assert_equals "reauthentication_reminder: override sets the next time an hour out" \
   "$(( next_reauth_notification_time - $(date +%s) > 3500 && next_reauth_notification_time - $(date +%s) <= 3600 ))" \
   "1"

rm -f "${notifications_sent}"

##### download exit code and completion check #####

# download_photos runs the real binary path, so stand a fake iCloudPD in its place. It prints
# FAKE_OUTPUT to stdout and exits with FAKE_EXIT, like the release binary does.
# Needs root (run_as uses su), which the docker run in the header gives you.
eval "$(extract_function run_as)"
eval "$(extract_function sync_log_next_line)"
eval "$(extract_function indexing_state_option)"
eval "$(extract_function warn_if_indexing_state_ignored)"
eval "$(extract_function flag_incomplete_download)"
eval "$(extract_function download_photos)"
log_debug() { :; }
user="root"; command_line=""; log_level="info"; skip_download="false"
mkdir -p /tmp/icloudpd /opt/icloudpd/bin
printf '#!/bin/ash\nprintf "%%b\\n" "${FAKE_OUTPUT}"\nexit "${FAKE_EXIT}"\n' > /opt/icloudpd/bin/icloudpd
chmod 755 /opt/icloudpd/bin/icloudpd
completed="2026-10-12 16:02:40 INFO     All photos and videos have been downloaded"
not_indexed="2026-10-14 15:39:59 INFO     Apple iCloud Photo Library has not finished indexing yet"

export FAKE_OUTPUT="${completed}" FAKE_EXIT=0
download_photos >/dev/null
assert_equals "download_photos: finished run is a success" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "0"
assert_equals "download_photos: finished run leaves no error" \
   "$(wc -c < /tmp/icloudpd/icloudpd_download_error | tr -d ' ')" "0"

export FAKE_OUTPUT="${completed}" FAKE_EXIT=1
download_photos >/dev/null
assert_equals "download_photos: records iCloudPD's own exit code" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "1"

export FAKE_OUTPUT="${not_indexed}" FAKE_EXIT=0
download_photos >/dev/null
assert_equals "download_photos: exit 0 without the completion message is a failure" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "1"
assert_equals "download_photos: failure names the last message" \
   "$(cat /tmp/icloudpd/icloudpd_download_error)" \
   "iCloudPD exited without finishing the download. Last message: ${not_indexed}"

export FAKE_OUTPUT="2026-10-12 16:02:40 INFO     All photos have been downloaded" FAKE_EXIT=0
download_photos >/dev/null
assert_equals "download_photos: skip_videos wording counts as finished" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "0"

# Libraries and albums append every run to one sync log, so an earlier run's completion message
# must not count for a later run.
printf '%s\n' "${completed}" > /tmp/icloudpd/icloudpd_sync.log
sync_log_start="$(sync_log_next_line)"
printf '%s\n' "${not_indexed}" >> /tmp/icloudpd/icloudpd_sync.log
echo 0 > /tmp/icloudpd/icloudpd_download_exit_code
> /tmp/icloudpd/icloudpd_download_error
flag_incomplete_download "${sync_log_start}"
assert_equals "flag_incomplete_download: only looks at this run's output" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "1"

skip_download="true"
download_photos >/dev/null
assert_equals "download_photos: skip_download is not flagged" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "0"

##### ignore_indexing_state #####

# With --ignore-indexing-state iCloudPD 1.34.0 warns at the start of the run and words the last
# line differently. That is still a run that got to the end.
indexing_ignored="2026-11-23 09:36:45 WARNING  Library PrimarySync is still reported as indexing (RUNNING on all 15 checks), continuing because of --ignore-indexing-state; the listing may be incomplete"
listed="2026-11-23 10:15:02 WARNING  All photos and videos that iCloud listed have been downloaded, but the listing may be incomplete: iCloud still reported the library as indexing and --ignore-indexing-state was used. A later run without the option picks up what is missing"
warnings_logged="/tmp/icloudpd_test_warnings"
log_warning() { printf '%s\n' "${1}" >> "${warnings_logged}"; }
skip_download="false"

: > "${warnings_logged}"
export FAKE_OUTPUT="${indexing_ignored}\n${listed}" FAKE_EXIT=0
download_photos >/dev/null
assert_equals "download_photos: ignore-indexing-state wording counts as finished" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "0"
assert_equals "download_photos: ignore-indexing-state run leaves no error" \
   "$(wc -c < /tmp/icloudpd/icloudpd_download_error | tr -d ' ')" "0"
assert_equals "download_photos: ignore-indexing-state run logs one warning" \
   "$(wc -l < "${warnings_logged}" | tr -d ' ')" "1"

: > "${warnings_logged}"
export FAKE_OUTPUT="${indexing_ignored}\n2026-11-23 10:15:02 WARNING  All photos that iCloud listed have been downloaded, but the listing may be incomplete" FAKE_EXIT=0
download_photos >/dev/null
assert_equals "download_photos: ignore-indexing-state with skip_videos wording counts as finished" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "0"

: > "${warnings_logged}"
export FAKE_OUTPUT="${indexing_ignored}\n${not_indexed}" FAKE_EXIT=0
download_photos >/dev/null
assert_equals "download_photos: ignored indexing state without the completion message is a failure" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "1"
assert_equals "download_photos: a run that did not finish logs no 'everything listed has been downloaded' warning" \
   "$(wc -l < "${warnings_logged}" | tr -d ' ')" "0"

# Seen on 14 Dec 2026: iCloud answered 502 near the end of the listing, and the wrapper still said
# everything listed had been downloaded.
: > "${warnings_logged}"
export FAKE_OUTPUT="${indexing_ignored}\n2026-12-14 12:48:46 ERROR    Bad Gateway (502)" FAKE_EXIT=1
download_photos >/dev/null
assert_equals "download_photos: a run stopped by a server error is a failure" \
   "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" "1"
assert_equals "download_photos: a run stopped by a server error logs no 'everything listed has been downloaded' warning" \
   "$(wc -l < "${warnings_logged}" | tr -d ' ')" "0"

: > "${warnings_logged}"
export FAKE_OUTPUT="${completed}" FAKE_EXIT=0
download_photos >/dev/null
assert_equals "download_photos: ordinary finished run logs no indexing warning" \
   "$(wc -l < "${warnings_logged}" | tr -d ' ')" "0"

unset ignore_indexing_state
assert_equals "indexing_state_option: nothing when unset" "$(indexing_state_option)" ""
ignore_indexing_state="false"
assert_equals "indexing_state_option: nothing when false" "$(indexing_state_option)" ""
ignore_indexing_state="true"
assert_equals "indexing_state_option: the option, with a leading space, when true" \
   "$(indexing_state_option)" " --ignore-indexing-state"

eval "$(extract_function command_line_builder)"
download_path="/home/user/iCloud"; auth_domain="com"; apple_id="someone@example.com"
photo_size="original"; set_exif_datetime="false"; keep_unicode="false"
live_photo_mov_filename_policy="suffix"; align_raw="as-is"
file_match_policy="name-size-dedup-with-suffix"; auto_delete="false"; delete_after_download="false"
skip_live_photos="false"; live_photo_size="original"; skip_videos="false"; folder_structure="{:%Y/%m}"
unset keep_icloud_recent_only keep_icloud_recent_days xmp_sidecar photo_album photo_library until_found recent_only skip_created_after skip_created_before

ignore_indexing_state="true"
command_line_builder
assert_equals "command_line_builder: adds the option when ignore_indexing_state is true" \
   "${command_line}" \
   "--directory /home/user/iCloud --cookie-directory /config --domain com --username someone@example.com --no-progress-bar --size original --folder-structure {:%Y/%m} --ignore-indexing-state"

ignore_indexing_state="false"
command_line_builder
assert_equals "command_line_builder: unchanged when ignore_indexing_state is false" \
   "${command_line}" \
   "--directory /home/user/iCloud --cookie-directory /config --domain com --username someone@example.com --no-progress-bar --size original --folder-structure {:%Y/%m}"

rm -f "${warnings_logged}"

unset FAKE_OUTPUT FAKE_EXIT
rm -f /opt/icloudpd/bin/icloudpd /tmp/icloudpd/icloudpd_sync.log /tmp/icloudpd/icloudpd_download_exit_code /tmp/icloudpd/icloudpd_download_error

##### reauth.sh #####
# reauth.sh has to move the current cookie out of the way before signing in. These run the real
# script against a stand-in for iCloudPD and check the cookie is put back when the sign-in fails.
# REAUTH_FAKE picks what the stand-in does: "mfa" writes a cookie with the trust token, "web" a
# cookie without it, and "fail" writes only a session file and exits 1, like a refused sign-in.

reauth_conf_saved=""
if [ -f /config/icloudpd.conf ]
then
   reauth_conf_saved="$(mktemp)"
   cp -p /config/icloudpd.conf "${reauth_conf_saved}"
fi
mkdir -p /config /tmp/icloudpd /opt/icloudpd/bin
printf 'user=root\napple_id=someone@example.com\nauth_china=false\n' > /config/icloudpd.conf
reauth_cookie="/config/someoneexamplecom"
cat > /opt/icloudpd/bin/icloudpd <<'FAKE'
#!/bin/ash
case "${REAUTH_FAKE}" in
   mfa) printf 'new X-APPLE-WEBAUTH-HSA-TRUST' > /config/someoneexamplecom; printf 'new session' > /config/someoneexamplecom.session ;;
   web) printf 'new web only' > /config/someoneexamplecom; printf 'new session' > /config/someoneexamplecom.session ;;
   fail) printf 'half a session' > /config/someoneexamplecom.session; echo "Apple iCloud is temporary refusing to serve icloudpd"; exit 1 ;;
esac
FAKE
chmod 755 /opt/icloudpd/bin/icloudpd

reauth_reset()
{
   rm -f "${reauth_cookie}" "${reauth_cookie}.session" "${reauth_cookie}.reauth-backup" "${reauth_cookie}.session.reauth-backup"
}

reauth_seed_old_cookie()
{
   printf 'old X-APPLE-WEBAUTH-HSA-TRUST' > "${reauth_cookie}"
   printf 'old session' > "${reauth_cookie}.session"
}

reauth_leftovers()
{
   ls /config | grep -c "reauth-backup"
}

reauth_reset; reauth_seed_old_cookie
REAUTH_FAKE=fail /bin/ash ./reauth.sh >/tmp/icloudpd_test_reauth_output 2>&1
reauth_exit=$?
assert_equals "reauth.sh: a failed sign-in puts the old cookie back" "$(cat "${reauth_cookie}")" "old X-APPLE-WEBAUTH-HSA-TRUST"
assert_equals "reauth.sh: a failed sign-in puts the old session file back" "$(cat "${reauth_cookie}.session")" "old session"
assert_equals "reauth.sh: a failed sign-in exits non-zero" "${reauth_exit}" "1"
assert_contains "reauth.sh: a failed sign-in says the cookie was put back" "$(cat /tmp/icloudpd_test_reauth_output)" "The previous cookie has been put back"
assert_equals "reauth.sh: a failed sign-in leaves no backup files" "$(reauth_leftovers)" "0"

reauth_reset; reauth_seed_old_cookie
REAUTH_FAKE=mfa /bin/ash ./reauth.sh >/tmp/icloudpd_test_reauth_output 2>&1
reauth_exit=$?
assert_equals "reauth.sh: a successful sign-in keeps the new cookie" "$(cat "${reauth_cookie}")" "new X-APPLE-WEBAUTH-HSA-TRUST"
assert_equals "reauth.sh: a successful sign-in keeps the new session file" "$(cat "${reauth_cookie}.session")" "new session"
assert_equals "reauth.sh: a successful sign-in exits zero" "${reauth_exit}" "0"
assert_equals "reauth.sh: a successful sign-in leaves no backup files" "$(reauth_leftovers)" "0"

reauth_reset; reauth_seed_old_cookie
REAUTH_FAKE=web /bin/ash ./reauth.sh >/tmp/icloudpd_test_reauth_output 2>&1
assert_equals "reauth.sh: a new cookie without the trust token doesn't replace one that has it" "$(cat "${reauth_cookie}")" "old X-APPLE-WEBAUTH-HSA-TRUST"

reauth_reset
REAUTH_FAKE=web /bin/ash ./reauth.sh >/tmp/icloudpd_test_reauth_output 2>&1
reauth_exit=$?
assert_equals "reauth.sh: with no old cookie, a new cookie is kept" "$(cat "${reauth_cookie}")" "new web only"
assert_equals "reauth.sh: with no old cookie, a new cookie exits zero" "${reauth_exit}" "0"

reauth_reset
REAUTH_FAKE=fail /bin/ash ./reauth.sh >/tmp/icloudpd_test_reauth_output 2>&1
reauth_exit=$?
assert_equals "reauth.sh: with no old cookie, a failed sign-in exits non-zero" "${reauth_exit}" "1"
assert_contains "reauth.sh: with no old cookie, a failed sign-in says so" "$(cat /tmp/icloudpd_test_reauth_output)" "there was no previous cookie to put back"

reauth_reset
rm -f /opt/icloudpd/bin/icloudpd /tmp/icloudpd_test_reauth_output /config/icloudpd.conf
if [ -n "${reauth_conf_saved}" ]
then
   mv "${reauth_conf_saved}" /config/icloudpd.conf
fi

printf '\n%s test(s), %s failure(s)\n' "${tests_run}" "${tests_failed}"
[ "${tests_failed}" -eq 0 ]
