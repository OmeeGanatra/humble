#!/bin/sh
# Launch readiness, checked rather than remembered.
#
#   sh tool/preflight.sh
#
# Every item here is something that silently breaks a real launch: a
# fabricated legal contact, a permanent auth bypass left enabled, rules
# that differ from the ones in this repo, a function that failed to
# deploy. Each check reads LIVE state (Firebase, the deployed ruleset)
# rather than trusting the working tree, because the working tree being
# correct is not the same as production being correct — a distinction
# this project has already been burned by twice.
#
# Exit 0 = ready to submit. Exit 1 = at least one blocker.
set -e

PROJECT=humble-app-bedca
PASS=0
FAIL=0

ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; PASS=$((PASS+1)); }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }
note() { printf '    %s\n' "$1"; }

TOKEN=$(gcloud auth print-access-token 2>/dev/null) || {
  echo "gcloud not authenticated — run: gcloud auth login" >&2
  exit 2
}

echo
echo "Humble — pre-launch preflight"
echo

# ---------------------------------------------------------------- legal
echo "Legal identity (lib/core/legal.dart)"
for field in grievanceOfficer grievanceEmail grievanceAddress operatorName privacyPolicyUrl; do
  value=$(sed -n "s/.*static const $field = '\(.*\)';.*/\1/p" lib/core/legal.dart)
  if [ -n "$value" ]; then
    ok "$field = $value"
  else
    bad "$field is empty"
    case $field in
      grievanceAddress)
        note "IT Rules 2021 r.3(2) requires a published address, not just an email." ;;
      privacyPolicyUrl)
        note "App Store Connect will not accept a submission without it." ;;
    esac
  fi
done

placeholders=$(grep -o '{{[A-Z_]*}}' docs/PRIVACY.md 2>/dev/null | sort -u | grep -v '{{PLACEHOLDER}}' || true)
if [ -z "$placeholders" ]; then
  ok "privacy policy has no unfilled placeholders"
else
  bad "privacy policy still has placeholders: $(echo "$placeholders" | tr '\n' ' ')"
fi
if grep -q '^\*\*Status: DRAFT' docs/PRIVACY.md 2>/dev/null; then
  bad "privacy policy is still marked DRAFT (needs a lawyer's pass, then drop the banner)"
else
  ok "privacy policy is no longer marked DRAFT"
fi
echo

# ------------------------------------------------------------------ auth
echo "Authentication"
CONFIG=$(curl -s -H "Authorization: Bearer $TOKEN" -H "x-goog-user-project: $PROJECT" \
  "https://identitytoolkit.googleapis.com/admin/v2/projects/$PROJECT/config")
echo "$CONFIG" | python3 -c "
import json,sys
d=json.loads(sys.stdin.read(), strict=False)
p=d.get('signIn',{}).get('phoneNumber',{})
tests=p.get('testPhoneNumbers') or {}
regions=(d.get('smsRegionConfig') or {}).get('allowlistOnly',{}).get('allowedRegions')
print('ENABLED' if p.get('enabled') else 'DISABLED')
print(len(tests))
print(','.join(sorted(tests)) if tests else '-')
print(','.join(regions) if regions else 'ALL')
" > /tmp/humble_auth.$$
{
  read -r enabled
  read -r testcount
  read -r testnums
  read -r regions
} < /tmp/humble_auth.$$
rm -f /tmp/humble_auth.$$

[ "$enabled" = "ENABLED" ] && ok "phone sign-in enabled" || bad "phone sign-in DISABLED"
if [ "$testcount" = "0" ]; then
  ok "no test phone numbers registered"
else
  bad "$testcount test phone number(s) still registered: $testnums"
  note "A test number is a permanent bypass: anyone who knows the code"
  note "signs in as that account without ever receiving an SMS."
  note "Remove in console → Authentication → Sign-in method → Phone."
fi
if [ "$regions" = "ALL" ]; then
  bad "SMS region policy allows ALL regions"
  note "An open policy is how SMS-pumping fraud runs up a bill."
else
  ok "SMS restricted to: $regions"
fi
echo

# ----------------------------------------------------------------- rules
echo "Deployed backend"
RULESET=$(curl -s -H "Authorization: Bearer $TOKEN" -H "x-goog-user-project: $PROJECT" \
  "https://firebaserules.googleapis.com/v1/projects/$PROJECT/releases/cloud.firestore" \
  | python3 -c "import json,sys; print(json.load(sys.stdin)['rulesetName'])")
curl -s -H "Authorization: Bearer $TOKEN" -H "x-goog-user-project: $PROJECT" \
  "https://firebaserules.googleapis.com/v1/$RULESET" \
  | python3 -c "
import json,sys
print(json.load(sys.stdin)['source']['files'][0]['content'], end='')
" > /tmp/humble_deployed.$$
if diff -q /tmp/humble_deployed.$$ firestore.rules >/dev/null 2>&1; then
  ok "deployed firestore.rules matches this repo byte for byte"
else
  bad "deployed rules DIFFER from firestore.rules — run: firebase deploy --only firestore:rules"
  note "$(diff /tmp/humble_deployed.$$ firestore.rules | head -4 | tr '\n' ' ')"
fi
rm -f /tmp/humble_deployed.$$

EXPECTED="assignVerificationPose closeExpiredMatches deleteAccount enforceSwipeLimit moderatePhoto onMatch onMessage"
LIVE=$(gcloud functions list --project "$PROJECT" --format="value(name,state)" 2>/dev/null)
for fn in $EXPECTED; do
  if echo "$LIVE" | grep -q "^$fn.*ACTIVE$"; then
    ok "function $fn ACTIVE"
  else
    bad "function $fn missing or not ACTIVE"
  fi
done

curl -s -H "Authorization: Bearer $TOKEN" -H "x-goog-user-project: $PROJECT" \
  "https://firestore.googleapis.com/v1/projects/$PROJECT/databases/(default)/collectionGroups/-/indexes" \
  | python3 -c "
import json,sys
idx=json.load(sys.stdin).get('indexes',[])
building=[i for i in idx if i.get('state')!='READY']
print(len(idx), len(building))
" > /tmp/humble_idx.$$
{ read -r total building; } < /tmp/humble_idx.$$
rm -f /tmp/humble_idx.$$
if [ "$building" = "0" ]; then
  ok "all $total Firestore indexes READY"
else
  bad "$building of $total indexes still building"
fi
echo

# -------------------------------------------------------------- delivery
echo "Notifications"
if [ -f ios/Runner/Runner.entitlements ] \
   && grep -q "aps-environment" ios/Runner/Runner.entitlements; then
  ok "push entitlement present"
else
  bad "push entitlement missing from ios/Runner/Runner.entitlements"
fi
note "APNs key upload cannot be checked from here — confirm in"
note "Firebase console → Project settings → Cloud Messaging."
echo

# ----------------------------------------------------------------- tests
echo "Test suites"
if flutter analyze >/dev/null 2>&1; then ok "flutter analyze clean"; else bad "flutter analyze reports issues"; fi
if flutter test >/dev/null 2>&1; then ok "dart tests pass"; else bad "dart tests FAIL"; fi
note "rules tests need the emulator: cd rules-tests && npm test"
echo

printf '%s passed, %s blocking\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then
  echo "NOT ready to submit."
  exit 1
fi
echo "Ready to submit."
