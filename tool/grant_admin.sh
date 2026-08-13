#!/bin/sh
# Grant (or revoke) Review-desk access by phone number.
#
#   sh tool/grant_admin.sh +918080808555
#   sh tool/grant_admin.sh +918080808555 --revoke
#
# Admin is NOT a phone number baked into the app: firestore.rules checks
# for an `admins/{uid}` document, and clients have no write path to that
# collection at all. So the only way in is to create the document for the
# uid behind a phone number — which is what this does, using your own
# gcloud credentials (owner access bypasses the rules).
#
# The account must have signed in at least once; until it does, Firebase
# has not minted a uid for the number and there is nothing to key on.
set -e

PROJECT=humble-app-bedca
PHONE="$1"
[ -n "$PHONE" ] || { echo "usage: $0 +<E164 phone> [--revoke]" >&2; exit 2; }
case "$PHONE" in +*) ;; *) echo "phone must be E.164, e.g. +918080808555" >&2; exit 2 ;; esac

TOKEN=$(gcloud auth print-access-token)

UID_=$(curl -s -X POST \
  -H "Authorization: Bearer $TOKEN" \
  -H "x-goog-user-project: $PROJECT" \
  -H "Content-Type: application/json" \
  "https://identitytoolkit.googleapis.com/v1/projects/$PROJECT/accounts:lookup" \
  -d "{\"phoneNumber\":[\"$PHONE\"]}" \
  | python3 -c "import json,sys; u=json.load(sys.stdin).get('users',[]); print(u[0]['localId'] if u else '')")

if [ -z "$UID_" ]; then
  echo "No account for $PHONE yet — sign in on the app once, then re-run." >&2
  exit 1
fi

DOC="https://firestore.googleapis.com/v1/projects/$PROJECT/databases/(default)/documents/admins/$UID_"

if [ "$2" = "--revoke" ]; then
  curl -s -X DELETE -H "Authorization: Bearer $TOKEN" "$DOC" >/dev/null
  echo "revoked review access: $PHONE ($UID_)"
else
  NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  curl -s -X PATCH -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
    "$DOC" \
    -d "{\"fields\":{\"at\":{\"timestampValue\":\"$NOW\"},\"phone\":{\"stringValue\":\"$PHONE\"}}}" \
    >/dev/null
  echo "granted review access: $PHONE ($UID_)"
fi
