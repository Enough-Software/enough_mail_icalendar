import 'package:enough_icalendar/enough_icalendar.dart';
import 'package:enough_mail/enough_mail.dart';

import 'extensions.dart';

class VMessageBuilder {
  VMessageBuilder._();

  /// Prepares a message builder with a request for the specified [calendar].
  static MessageBuilder prepareFromCalendar(
    VCalendar calendar, {
    List<MailAddress> toRecipients = const [],
    List<MailAddress> ccRecipients = const [],
    List<MailAddress> bccRecipients = const [],
    String? plainTextPart,
    MailAddress? from,
    String filename = 'invite.ics',
    String? subject,
  }) {
    final organizer = calendar.organizer;
    if (from == null && (organizer == null || organizer.email == null)) {
      throw StateError(
        'Either the [from] parameter must be set or the calendar requires a child with an [organizer] set.',
      );
    }

    final builder = MessageBuilder.prepareMultipartMixedMessage();
    builder.subject = subject ?? calendar.summary ?? 'Invite';
    final fromSender = from ?? calendar.organizerMailAddress!;
    builder.from = [fromSender];
    if (toRecipients.isEmpty && ccRecipients.isEmpty && bccRecipients.isEmpty) {
      final attendees = calendar.attendees;
      if (attendees == null || attendees.isEmpty) {
        throw StateError(
          'Warning: neither recipients specified nor attendees found in calendar',
        );
      }
      builder.to = calendar.attendeeMailAddresses;
    } else {
      builder.to = toRecipients;
      builder.cc = ccRecipients;
      builder.bcc = bccRecipients;
    }
    final partBuilder = builder.addMultipartAlternative();

    final text =
        plainTextPart ??
        calendar.description ??
        calendar.summary ??
        'This message contains an calendar invite';
    partBuilder.addTextPlain(text);
    final calendarText = _serializeCalendar(calendar);
    final calendarPart = partBuilder.addText(
      calendarText,
      mediaType: MediaSubtype.textCalendar.mediaType,
      transferEncoding: TransferEncoding.base64,
    );
    if (calendar.method != null) {
      final contentType = calendarPart.contentType!;
      contentType.parameters['method'] = calendar.method!.name;
    }
    // add attachments:
    builder.addText(
      calendarText,
      mediaType: MediaType.fromText('application/ics'),
      transferEncoding: TransferEncoding.base64,
      disposition: ContentDispositionHeader.from(
        ContentDisposition.attachment,
        filename: filename,
      ),
    );
    return builder;
  }

  static String _serializeCalendar(VCalendar calendar) {
    // enough_icalendar currently folds by UTF-16 code units. Unfold before
    // UTF-8 encoding so any split surrogate pairs are joined again.
    final output = StringBuffer();
    for (final line in VComponent.unfold(calendar.toString())) {
      var lineBytes = 0;
      for (final rune in line.runes) {
        final bytes = switch (rune) {
          <= 0x7F => 1,
          <= 0x7FF => 2,
          <= 0xFFFF => 3,
          _ => 4,
        };
        // RFC 5545 §3.1 counts octets, including the continuation space.
        if (lineBytes + bytes > 75) {
          output.write('\r\n ');
          lineBytes = 1;
        }
        output.writeCharCode(rune);
        lineBytes += bytes;
      }
      output.write('\r\n');
    }
    return output.toString();
  }

  static MessageBuilder prepareCalendarReply(
    VCalendar calendar,
    ParticipantStatus participantStatus,
    MailAddress from, {
    String? comment,
    String productId = 'enough_mail with enough_icalendar',
    String icsFilename = 'reply.ics',
  }) {
    final organizer = calendar.organizer;
    if (organizer == null || organizer.email == null) {
      throw StateError(
        'VCALENDAR has no organizer or the organizer has no email: $organizer',
      );
    }
    final reply = calendar.replyWithParticipantStatus(
      participantStatus,
      attendeeEmail: from.email,
      comment: comment,
      productId: productId,
    );
    final subject = MessageBuilder.createReplySubject(
      calendar.summary ?? 'Invite',
    );
    final messageBuilder = prepareFromCalendar(
      reply,
      from: from,
      toRecipients: [organizer.mailAddress!],
      filename: icsFilename,
      plainTextPart:
          comment ??
          '"${calendar.summary}" is ${participantStatus.name} by $from.',
      subject: subject,
    );
    return messageBuilder;
  }
}
