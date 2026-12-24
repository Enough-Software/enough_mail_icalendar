import 'dart:convert';
import 'dart:io';

import 'package:enough_icalendar/enough_icalendar.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:enough_mail_icalendar/enough_mail_icalendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads a nested Google Calendar request with a duplicate ICS file', () {
    final message = _readFixture('meet-meeting-invite.eml');
    final part = _calendarParts(message).single;
    final attachment = message.allPartsFlat.singleWhere(
      (part) => part.mediaType.text == 'application/ics',
    );
    expect(message.mediaType.sub, MediaSubtype.multipartMixed);
    expect(
      message.parts!.first.mediaType.sub,
      MediaSubtype.multipartAlternative,
    );
    expect(
      part.getHeaderValue('Content-Transfer-Encoding'),
      'quoted-printable',
    );
    expect(attachment.decodeFileName(), 'invite.ics');
    expect(attachment.decodeContentVCalendar(), isNull);

    final calendar = part.decodeContentVCalendar()!;
    expect(calendar.method, Method.request);
    expect(calendar.uid, '65m17hsdolmotv3kvmrtg40ont@google.com');
    expect(calendar.summary, 'Meeeeet me HTML');
    expect(calendar.description, contains('Ändra inte det här avsnittet'));
    expect(calendar.description, contains('http://example.com?foo=bar.'));
    expect(calendar.attendeeMailAddresses!.last.email, 'homer@example.com');
    expect(
      calendar.children.whereType<VEvent>().single.start,
      DateTime.utc(2021, 3, 22, 9, 30),
    );
  });

  test('reads an Exchange request and builds an acceptance reply', () {
    final message = _readFixture('outlook-test-invite.eml');
    final part = _calendarParts(message).single;
    expect(message.mediaType.sub, MediaSubtype.multipartAlternative);
    expect(part.getHeaderValue('Content-Transfer-Encoding'), 'base64');

    final invite = part.decodeContentVCalendar()!;
    expect(invite.method, Method.request);
    expect(invite.summary, 'Testaus');
    expect(
      invite.children.whereType<VTimezone>().single.timezoneId,
      'FLE Standard Time',
    );
    expect(invite.organizerMailAddress!.email, 'marge@example.org');
    final attendee = invite.attendeeMailAddresses!.single;
    expect(attendee.email, 'homer@example.org');

    final reply = _roundTrip(
      VMessageBuilder.prepareCalendarReply(
        invite,
        ParticipantStatus.accepted,
        attendee,
      ),
    );
    expect(reply.to!.single.email, 'marge@example.org');
    final replyPart = _calendarParts(reply).single;
    expect(replyPart.getHeaderContentType()!.parameters['method'], 'REPLY');
    final calendar = replyPart.decodeContentVCalendar()!;
    expect(calendar.method, Method.reply);
    expect(calendar.uid, invite.uid);
    expect(
      calendar.attendees!.single.participantStatus,
      ParticipantStatus.accepted,
    );
  });

  test('reads a top-level 7bit request from RFC 6047 section 4.1', () {
    final message = MimeMessage.parseFromText(
      _crlf('''From: sman@netscape.example.com
To: stevesil@microsoft.example.com
Subject: Phone Conference
MIME-Version: 1.0
Content-Type: text/calendar; method=REQUEST; charset=US-ASCII
Content-Transfer-Encoding: 7bit

BEGIN:VCALENDAR
PRODID:-//Example/ExampleCalendarClient//EN
METHOD:REQUEST
VERSION:2.0
BEGIN:VEVENT
ORGANIZER:mailto:man@netscape.example.com
ATTENDEE;ROLE=CHAIR;PARTSTAT=ACCEPTED:mailto:man@netscape.example.com
ATTENDEE;RSVP=YES:mailto:stevesil@microsoft.example.com
DTSTAMP:19970611T190000Z
DTSTART:19970701T210000Z
DTEND:19970701T230000Z
SUMMARY:Phone Conference
DESCRIPTION:Please review the attached document.
UID:calsvr.example.com-873970198738777
ATTACH:ftp://ftp.bar.example.com/pub/docs/foo.doc
STATUS:CONFIRMED
END:VEVENT
END:VCALENDAR
'''),
    );
    final calendar = message.decodeContentVCalendar()!;
    expect(calendar.method, Method.request);
    expect(calendar.uid, 'calsvr.example.com-873970198738777');
    expect(
      calendar.children.whereType<VEvent>().single['ATTACH']!.textValue,
      'ftp://ftp.bar.example.com/pub/docs/foo.doc',
    );
  });

  test('resends a Google request using valid UTF-8 calendar folding', () {
    final google = _readFixture('meet-meeting-invite.eml');
    final invite = _calendarParts(google).single.decodeContentVCalendar()!;
    // Force folding through multibyte text, including UTF-16 surrogate pairs.
    final description = '${invite.description}\n${'é漢😀' * 40}';
    invite.children.whereType<VEvent>().single.description = description;
    final message = _roundTrip(VMessageBuilder.prepareFromCalendar(invite));
    final part = _calendarParts(message).single;
    final contentType = part.getHeaderContentType()!;
    expect(contentType.charset?.toLowerCase(), 'utf-8');
    expect(contentType.parameters['method'], 'REQUEST');
    expect(
      part.getHeaderValue('Content-Transfer-Encoding'),
      anyOf('base64', 'quoted-printable'),
    );
    expect(part.decodeContentVCalendar()!.description, description);
    final calendarText = part.decodeContentText()!;
    for (final line in calendarText.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
    }
    final attachment = message.allPartsFlat.singleWhere(
      (part) => part.mediaType.text == 'application/ics',
    );
    expect(attachment.decodeContentBinary(), utf8.encode(calendarText));
  });
}

String _crlf(String text) => text.replaceAll(RegExp(r'\r?\n'), '\r\n');

MimeMessage _readFixture(String filename) => MimeMessage.parseFromData(
  utf8.encode(_crlf(File('test/fixtures/$filename').readAsStringSync())),
);

Iterable<MimePart> _calendarParts(MimeMessage message) => message.allPartsFlat
    .where((part) => part.mediaType.sub == MediaSubtype.textCalendar);

MimeMessage _roundTrip(MessageBuilder builder) =>
    MimeMessage.parseFromText(builder.buildMimeMessage().renderMessage());
