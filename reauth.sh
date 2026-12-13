#!/bin/ash

run_as()
{
   local command_to_run
   command_to_run="${1}"
   if [ "$(id -u)" = 0 ]
   then
      su "${user:-user}" -s /bin/ash -c "${command_to_run}"
   else
      /bin/ash -c "${command_to_run}"
   fi
}

user="$(grep "^user=" /config/icloudpd.conf | awk -F= '{print $2}')"
apple_id="$(grep "^apple_id=" /config/icloudpd.conf | awk -F= '{print $2}')"
auth_china="$(grep "^auth_china=" /config/icloudpd.conf | awk -F= '{print $2}')"
mfa_no_auto_push="$(grep -m1 '^mfa_no_auto_push=' /config/icloudpd.conf | cut -d= -f2-)"
cookie_file="$(echo -n "${apple_id//[^a-z0-9_]/}")"
auth_domain="com"
mfa_options=""

if [ "${auth_china:-false}" = "true" ]
then
   auth_domain="cn"
fi

if [ "${mfa_no_auto_push:-false}" = "true" ]
then
   mfa_options="--mfa-no-auto-push"
fi

# The current cookie has to be out of the way, or iCloudPD reuses it instead of signing in again.
# Move it aside rather than deleting it: if the sign-in fails (Apple refusing the request, a wrong
# code, a dropped connection) it is put back below, so a cookie that is still valid isn't lost
cookie_path="/config/${cookie_file}"
cookie_backup="${cookie_path}.reauth-backup"
session_backup="${cookie_path}.session.reauth-backup"
rm -f "${cookie_backup}" "${session_backup}"

if [ -f "${cookie_path}" ]
then
   mv "${cookie_path}" "${cookie_backup}"
fi

if [ -f "${cookie_path}.session" ]
then
   mv "${cookie_path}.session" "${session_backup}"
fi

run_as "/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory /config --auth-only --domain ${auth_domain} ${mfa_options} | tee /tmp/icloudpd/reauth.log"

rm -f /tmp/icloudpd/reauth.log

# The sign-in worked if it left a cookie that is at least as good as the old one: a cookie exists,
# and it has the multi-factor authentication trust token if the old one had it
reauth_succeeded="false"
if [ -f "${cookie_path}" ]
then
   if grep -q "X-APPLE-WEBAUTH-HSA-TRUST" "${cookie_path}" || ! grep -q "X-APPLE-WEBAUTH-HSA-TRUST" "${cookie_backup}" 2>/dev/null
   then
      reauth_succeeded="true"
   fi
fi

if [ "${reauth_succeeded}" = "true" ]
then
   rm -f "${cookie_backup}" "${session_backup}"
elif [ -f "${cookie_backup}" ]
then
   rm -f "${cookie_path}" "${cookie_path}.session"
   mv "${cookie_backup}" "${cookie_path}"
   if [ -f "${session_backup}" ]
   then
      mv "${session_backup}" "${cookie_path}.session"
   fi
   echo "$(date '+%Y-%m-%d %H:%M:%S') WARNING  Re-authentication did not complete. The previous cookie has been put back, so nothing has changed"
   exit 1
else
   rm -f "${session_backup}"
   echo "$(date '+%Y-%m-%d %H:%M:%S') ERROR    Re-authentication did not complete, and there was no previous cookie to put back"
   exit 1
fi
