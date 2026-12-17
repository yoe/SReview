package SReview::Schedule::Penta::Talk;

use Moose;
use DateTime;
use DateTime::Format::ISO8601;
use DateTime::Duration;
use SReview::Schedule::Base::Room;

extends 'SReview::Schedule::Base::Talk';

has 'schedref' => (
	is => 'ro',
	isa => 'Ref',
	required => 1,
);

has 'day' => (
	is => 'ro',
	isa => 'DateTime',
	required => 1,
);

sub _load_slug {
	return shift->schedref->child('slug')->value();
}

sub _load_starttime {
	my $self = shift;
	my $rv = DateTime::Format::ISO8601->parse_datetime($self->day);
	my $time = $self->schedref->child('start')->value();
	my $dur;
	if($time =~ /^([0-9]{2}):([0-9]{2})$/) {
		$dur = DateTime::Duration->new(hours => $1, minutes => $2);
	} else {
		die "Could not parse starttime: <start> attribute of talk \"" . $self->title . "\" does not parse as time";
	}
	$rv->add_duration($dur);
	return $rv;
}

sub _load_length {
	my $self = shift;
	my $time = $self->schedref->child('duration')->value();
	if($time =~ /^([0-9]{2}):([0-9]{2})$/) {
		return DateTime::Duration->new(hours => $1, minutes => $2);
	}
	die "Could not parse duration: <duration> attribute of talk \"" . $self->title . "\" does not parse as time";
}

sub xml_helper($$) {
	my $self = shift;
	my $name = shift;
	my $rv = $self->schedref->child($name);
	return $rv->value if defined($rv);
	return undef;
}

sub _load_title {
	return shift->xml_helper('title');
}

sub _load_upstreamid {
	return shift->schedref->attribute('id');
}

sub _load_subtitle {
	return shift->xml_helper('subtitle');
}

sub _load_track {
	my $self = shift;
	my $track = $self->xml_helper('track');
	return $self->event_object->root_object->track_type->new(name => $track, talk_object => $self) if defined($track);
	return undef;
}

sub _load_description {
	my $self = shift;

	if(defined(my $desc = $self->xml_helper('description'))) {
		return $desc;
	}
	return $self->xml_helper('abstract');
}

sub _load_speakers {
	my $self = shift;
	my $rv = [];

	my $speaker_type = $self->event_object->root_object->speaker_type;

	foreach my $person($self->schedref->child('persons')->children('person')) {
		next if $person eq '';
		push @$rv, "$speaker_type"->new(name => $person->value(), upstreamid => $person->attribute('id'), talk_object => $self);
	}
	return $rv;
}

no Moose;

package SReview::Schedule::Penta::Event;

use Moose;
use DateTime::Format::ISO8601;

extends 'SReview::Schedule::Base::Event';

has 'schedref' => (
	is => 'ro',
	isa => 'Ref',
	required => 1,
);

sub _load_name {
	return shift->schedref->child('conference')->child('title')->value();
}

sub _load_talks {
	my $self = shift;
	my $rv = [];
	my %rooms;
	my $talktype = $self->root_object->talk_type;
	my $roomtype = $self->root_object->room_type;
	return $rv unless(grep(/^day$/, $self->schedref->children_names));
	foreach my $day($self->schedref->children('day')) {
		my $dt = DateTime::Format::ISO8601->parse_datetime($day->attribute('date'));
		next unless(grep(/^room$/, $day->children_names));
		foreach my $room($day->children('room')) {
			my $roomname = $room->attribute('name');
			if(!exists($rooms{$roomname})) {
				$rooms{$roomname} = "$roomtype"->new(name => $roomname, event_object => $self);
			}
			next unless (grep(/^event$/, $room->children_names) == 1);
			foreach my $talk($room->children('event')) {
				push @$rv, "$talktype"->new(room => $rooms{$roomname}, schedref => $talk, day => $dt, event_object => $self);
			}
		}
	}
	return $rv;
}

package SReview::Schedule::Penta;

=head1 NAME

SReview::Schedule::Penta - sreview-import schedule parser for the Pentabarf XML format

=head1 SYNOPSIS

  $schedule_format = "penta";
  $schedule_options = { url => "https://example.org/schedule.xml" };

=head1 DESCRIPTION

This module is a schedule parser for L<sreview-import> that converts a
Pentabarf XML schedule into the objects expected by the importer.

Pentabarf XML is a very common conference schedule format and is produced by
most conference management systems. It is the preferred format for schedule
exports into SReview.

The Wafer conference management system produces a slightly different variant
of Pentabarf XML. Its differences matter for SReview. Use
L<SReview::Schedule::Wafer> for a Wafer export.

=head2 Terminology

Pentabarf and SReview use the word "event" differently:

=over 4

=item *

A Pentabarf C<conference> is an SReview I<event>.

=item *

A Pentabarf C<event> element is an SReview I<talk>.

=back

A room may contain multiple Pentabarf C<event> elements. Those are multiple
SReview talks in that room, not multiple SReview events.

=head2 Parser options

=over 4

=item C<url> (required)

The URL of the schedule. It may be a local C<file://> URL or an HTTP(S) URL.

=back

=head2 XML structure

A minimal schedule has a C<schedule> root, a conference title, one or more
days, rooms within each day, and one or more C<event> elements (SReview
talks) within each room:

    <schedule>
      <conference>
        <title>testevent</title>
      </conference>
      <day date="2026-06-01">
        <room name="main">
          <event id="quickstart-talk">
            <slug>quickstart-talk</slug>
            <title>A quickstart talk</title>
            <start>13:00</start>
            <duration>00:01</duration>
            <description>A description.</description>
            <persons>
              <person id="sammy">Sammy Speaker</person>
            </persons>
          </event>
        </room>
      </day>
    </schedule>

=head2 Field mapping

A Pentabarf file describes one SReview event. The XML elements map to
SReview fields as follows:

=over 4

=item C<conference/title> -> SReview event name

The conference title becomes the event name. It must match the active
C<event> configuration for the web interface and dispatcher to process the
talks.

=item C<day/@date> -> the date used for talk start times

An ISO 8601 date. Each day contains rooms, and each room contains C<event>
elements, which are SReview talks. A room name may appear on multiple days.

=item C<day/room/@name> -> room name

The room name is taken from the room's parent element, not from an
C<< <event><room> >> child. The parser does not read alternate or output room
names.

=item C<event/@id> -> talk upstream ID

The stable identifier used to match the talk on re-import.

=item C<event/slug> -> talk slug

The stable output and URL filename component. It is required here; it is not
derived from the title.

=item C<event/title> -> talk title

The talk title.

=item C<event/subtitle> -> talk subtitle

The optional subtitle.

=item C<event/start> -> part of the talk start time

C<HH:MM> only. The start time is the day's date plus this time; seconds are
not accepted. An C<< <event><date> >> element is not used.

=item C<event/duration> -> talk end time

C<HH:MM> only. SReview calculates the end time from the start time and this
duration.

=item C<event/description>, C<event/abstract> -> talk description

C<description> is used when present; otherwise C<abstract> is used.

=item C<event/track> -> track name

The track name as text. No track ID or email is read from this element.

=item C<event/persons/person> -> speaker name

Each person's text is the speaker name. The optional C<id> attribute becomes
the speaker upstream ID; set it so re-import can match the speaker.

=back

The schedule XSD declares C<persons> optional, but the current parser calls
C<children> on it unconditionally. Include an empty C<< <persons/> >> element
when a talk has no speakers; omitting it currently causes an error.

Elements that are not listed above are not read by this parser. In
particular, C<event/date>, C<event/room>, C<event/@guid>, C<event/type>,
C<event/language>, C<event/recording>, C<event/links>, C<event/attachments>,
and C<event/url> do not affect the imported talk.

=head2 Known limitations

The parser does not expose talk flags, C<extra_data>, or the C<filtered>
attribute. The C<filtered> wrapper parser is intended for filtering, but
currently fails; see the metaparsers section of the schedule formats
reference. It also does not expose room alternate/output names or track
email/ID values.

=head1 BUGS

The schedule XSD declares C<persons> optional, and a missing element should
import the talk with no speakers.

See L<issue 34|https://salsa.debian.org/debconf-video-team/sreview/-/issues/34>.

=head1 SEE ALSO

L<SReview::Schedule::Multi>, L<SReview::Schedule::Wafer>,
L<sreview-import>

=cut

use Moose;
use XML::SimpleObject;
use SReview::Schedule::Base;

extends 'SReview::Schedule::Base';

sub _load_talk_type {
	return 'SReview::Schedule::Penta::Talk';
}

sub _load_event_type {
	return 'SReview::Schedule::Penta::Event';
}

sub _load_speaker_type {
	return 'SReview::Schedule::Base::Speaker';
}

sub _load_events {
	my $self = shift;
	my $xml = XML::SimpleObject->new(XML => $self->_get_raw);
	my %args = (
		schedref => $xml->child('schedule'),
		root_object => $self,
	);
	if($self->has_timezone) {
		$args{timezone} = $self->timezone;
	}
	return [$self->event_type->new(%args)];
}

1;
