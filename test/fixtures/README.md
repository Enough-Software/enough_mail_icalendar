# iMIP interoperability fixtures

These messages are from Thunderbird’s public [calendar invitation test corpus](https://github.com/mozilla/releases-comm-central/tree/cf7bd811fb24fdb39d3489cc038c4fa29448d4b0/calendar/test/browser/invitations/data) (MPL 2.0):

- [`meet-meeting-invite.eml`](https://github.com/mozilla/releases-comm-central/blob/cf7bd811fb24fdb39d3489cc038c4fa29448d4b0/calendar/test/browser/invitations/data/meet-meeting-invite.eml): Google Calendar `REQUEST`, with a quoted-printable UTF-8 calendar nested in `multipart/mixed` → `multipart/alternative` and a separate `application/ics` copy. The human-readable bodies were shortened and live meeting links removed from both calendar copies; the original calendar encoding and folding are otherwise retained.
- [`outlook-test-invite.eml`](https://github.com/mozilla/releases-comm-central/blob/cf7bd811fb24fdb39d3489cc038c4fa29448d4b0/calendar/test/browser/invitations/data/outlook-test-invite.eml): Outlook/Exchange `REQUEST` with a base64 calendar, an embedded `VTIMEZONE`, and Microsoft extension properties.

The files are stored with LF line endings and restored to MIME CRLF in the test loader. No test accesses the network.
