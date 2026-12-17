package SReview::Schedule::Wafer::Talk;

use Moose;
use Mojo::Util 'slugify';
use DateTime::Format::ISO8601;

extends 'SReview::Schedule::Penta::Talk';

sub _load_upstreamid {
	return shift->schedref->attribute('guid');
}

sub _load_slug {
	return shift->xml_helper('slug');
}

sub _load_speakers {
	my $self = shift;

	return [] if (grep(/^persons$/, $self->schedref->children_names) == 0);
	return $self->SUPER::_load_speakers;
}

sub _load_filtered {
	my $rec = shift->schedref->child("recording");
	return 0 unless defined($rec);
	return 1 if $rec->child("optout")->value eq "true";
	return 0;
}

sub _load_starttime {
	return DateTime::Format::ISO8601->parse_datetime(shift->xml_helper('date'));
}

no Moose;

package SReview::Schedule::Wafer::Event;

use Moose;
use DateTime::TimeZone;

extends 'SReview::Schedule::Penta::Event';

sub _load_timezone {
	my $self = shift;
	my $timezone = DateTime::TimeZone->new(name => $self->schedref->child('time_zone_name'));
	return DateTime::TimeZone->new(name => $timezone->value) if defined($timezone);
	return $self->SUPER::_load_timezone;
}

no Moose;

package SReview::Schedule::Wafer;

use Moose;
use SReview::Schedule::Penta;

extends 'SReview::Schedule::Penta';

=head1 NAME

SReview::Schedule::Wafer - sreview-import schedule parser for the Wafer variant of Pentabarf XML

=head1 SYNOPSIS

  $schedule_format = "wafer";
  $schedule_options = { url => "https://example.org/schedule.xml" };

=head1 DESCRIPTION

This module is a schedule parser for L<sreview-import> that reads the
Pentabarf-compatible XML schedule produced by the Wafer conference
management system (L<https://github.com/CTPUG/wafer>).

It is a subclass of L<SReview::Schedule::Penta> and changes only the
parts where Wafer differs. Use this parser for a Wafer export and
L<SReview::Schedule::Penta> for a general Pentabarf export.

Read the L<SReview::Schedule::Penta> documentation for the common
terminology, XML structure, and field mapping. This page documents only
the differences.

=head2 Parser options

The parser takes the same C<url> option as
L<SReview::Schedule::Penta>. Wafer timestamps include a UTC offset, so a
C<timezone> option does not change the imported talk start and end times.

Accessing the event timezone without a parser-level C<timezone> option
currently raises an error; the parser does not read
C<conference/time_zone_name> yet. L<sreview-import> does not read the event
timezone, and talk start times come from C<event/date>, which includes the
offset.

=head2 Differences from Pentabarf

=over 4

=item Stable talk ID

Pentabarf uses C<event/@id>. Wafer sets C<event/@id> to the schedule
item's primary key, which changes when a talk is rescheduled, and puts
the stable identifier in C<event/@guid>. The Wafer parser uses C<guid>.

    <event id="42" guid="wafer-guid-1">

=item Start time

Pentabarf uses C<day/@date> plus C<event/start>. Wafer writes a complete
ISO 8601 timestamp with a UTC offset in C<event/date>; the Wafer parser
uses that value and ignores C<event/start>.

    <date>2026-06-01T13:00:00+02:00</date>

=item Filtering

Wafer writes C<recording/optout>. The Wafer parser maps a true value to
the talk's C<filtered> flag. The Pentabarf parser does not read a
filtering element.

    <recording>
      <optout>true</optout>
    </recording>

=item Missing speakers

The Pentabarf parser currently requires a C<persons> element. The Wafer parser
returns an empty speaker list when C<persons> is absent, which matches Wafer's
export for schedule items that are not talks.

=item Subtitles and abstracts

Wafer's current export writes empty C<subtitle> and C<abstract>
elements. Imported talks therefore have an empty subtitle, and the
description comes from C<description> rather than C<abstract>.

=item Talks without a track

Wafer writes C<No Track> when a talk has no track. SReview creates or
matches a track with that name, so such talks are not trackless in the
SReview database. A Pentabarf file can omit the element, which leaves the
talk without a track.

=back

=head2 Ignored Wafer elements

The Wafer parser does not read C<event/@id>, C<event/start>,
C<event/room>, C<event/type>, C<event/url>,
C<event/recording/license>, or C<person/@contact>. It also does not read
the conference header elements other than C<title>. Elements that the
Pentabarf parser ignores are also ignored unless listed above.

=head2 Known limitations

=over 4

=item *

The parser does not expose talk flags, C<extra_data>, or a generic
filtering attribute. Filtering comes only from C<recording/optout>.

=item *

The parser expects C<recording/optout> when a C<recording> element is
present. A hand-written file that includes C<recording> but omits
C<optout> causes an error for that talk. Wafer's export writes it for
each event.

=item *

The parser does not expose room alternate/output names or track email/ID
values. These are inherited from the Pentabarf parser.

=back

=head1 BUGS

A Wafer event should read its timezone from C<conference/time_zone_name> and
fall back to the parser option or base timezone when absent.

See L<issue 35|https://salsa.debian.org/debconf-video-team/sreview/-/issues/35>.

=head1 SEE ALSO

L<SReview::Schedule::Penta>, L<SReview::Schedule::Multi>,
L<SReview::Schedule::Filtered>, L<sreview-import>

=cut

sub _load_talk_type {
	return 'SReview::Schedule::Wafer::Talk';
}

sub _load_event_type {
	return 'SReview::Schedule::Wafer::Event';
}

no Moose;

1;
