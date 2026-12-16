package SReview::Schedule::Yaml::Room;

use Moose;

extends "SReview::Schedule::Base::Room";

has 'schedref' => (
	is => 'ro',
	isa => 'HashRef',
	required => 1,
);

sub _load_name {
	my $self = shift;
	return $self->schedref->{name} if(exists $self->schedref->{name});
	return $self->SUPER::_load_name;
}

sub _load_altname {
	my $self = shift;
	return $self->schedref->{altname} if(exists $self->schedref->{altname});
	return $self->SUPER::_load_altname;
}

sub _load_outputname {
	my $self = shift;
	return $self->schedref->{outputname} if(exists $self->schedref->{outputname});
	return $self->SUPER::_load_outputname;
}

no Moose;
package SReview::Schedule::Yaml::Track;

use Moose;

extends 'SReview::Schedule::Base::Track';

has 'schedref' => (
	is => 'ro',
	isa => 'HashRef',
	required => 1,
);

sub _load_name {
	my $self = shift;
	return $self->schedref->{name} if (exists($self->schedref->{name}));
	return $self->SUPER::_load_name;
}

sub _load_email {
	my $self = shift;
	return $self->schedref->{email} if (exists($self->schedref->{email}));
	return $self->SUPER::_load_email;
}

sub _load_upstreamid {
	my $self = shift;
	return $self->schedref->{id} if (exists($self->schedref->{id}));
	return $self->SUPER::_load_upstreamid;
}

no Moose;
package SReview::Schedule::Yaml::Talk;

use Moose;
use DateTime::Format::Strptime;
use SReview::Schedule::Base;

extends 'SReview::Schedule::Base::Talk';

has 'schedref' => (
	is => 'ro',
	isa => 'HashRef',
	required => 1,
);

has 'time_format' => (
	isa => 'Str',
	is => 'ro',
	lazy => 1,
	default => '%F %R',
);

has 'timezone' => (
	isa => 'DateTime::TimeZone',
	is => 'ro',
	default => sub { DateTime::TimeZone->new(name =>'UTC') },
);

has 'date_parser' => (
	is => 'ro',
	isa => 'DateTime::Format::Strptime',
	lazy => 1,
	builder => '_build_datetime',
);

sub _build_datetime {
	my $self = shift;
	return DateTime::Format::Strptime->new(pattern => $self->time_format, time_zone => $self->timezone);
}

sub _load_room {
	my $self = shift;
	return $self->SUPER::_load_room unless exists($self->schedref->{room});
	return $self->event_object->root_object->room_type->new(schedref => $self->schedref->{room}, event_object => $self->event_object) if (ref $self->schedref->{room} eq "HASH");
	# Not $self->room_type here, because we're falling back on the Base type
	return SReview::Schedule::Base::Room->new(name => $self->schedref->{room}, event_object => $self->event__object);
}

sub _load_slug {
	my $self = shift;
	if(exists($self->schedref->{slug})) {
		return $self->schedref->{slug};
	} else {
		return $self->SUPER::_load_slug;
	}
}

sub _load_starttime {
	my $self = shift;
	return $self->date_parser->parse_datetime($self->schedref->{starttime})
}

sub _load_endtime {
	my $self = shift;
	if(exists $self->schedref->{endtime}) {
		return $self->date_parser->parse_datetime($self->schedref->{endtime});
	} else {
		return $self->SUPER::_load_endtime;
	}
}

sub _load_length {
	my $self = shift;
	if(exists $self->schedref->{length_minutes}) {
		return DateTime::Duration->new(minutes => $self->schedref->{length_minutes});
	} else {
		return $self->SUPER::_load_length;
	}
}

sub _load_title {
	return shift->schedref->{title};
}

sub _load_subtitle {
	my $self = shift;
	if(exists $self->schedref->{subtitle}) {
		return $self->schedref->{subtitle};
	} else {
		return $self->SUPER::_load_subtitle;
	}
}

sub _load_upstreamid {
	my $self = shift;
	if(exists $self->schedref->{id}) {
		return $self->schedref->{id};
	} else {
		return $self->SUPER::_load_upstreamid;
	}
}

sub _load_track {
	my $self = shift;
	if(exists $self->schedref->{track}) {
		return $self->event_object->root_object->track_type->new(schedref => $self->schedref->{track}, talk_object => $self);
	} else {
		return $self->SUPER::_load_track;
	}
}

sub _load_description {
	my $self = shift;
	if(exists $self->schedref->{description}) {
		return $self->schedref->{description};
	} else {
		return $self->SUPER::_load_description;
	}
}

sub _load_flags {
	my $self = shift;
	if(exists $self->schedref->{flags}) {
		return $self->schedref->{flags};
	} else {
		return $self->SUPER::_load_flags;
	}
}

sub _load_speakers {
	my $self = shift;
	return $self->SUPER::_load_speakers unless exists $self->schedref->{speakers};
	my $rv = [];
	foreach my $speaker(@{$self->schedref->{speakers}}) {
		if(ref $speaker eq 'HASH') {
			push @$rv, $self->event_object->root_object->speaker_type->new(%$speaker, talk_object => $self);
		} else {
			# Fall back on base implementation
			push @$rv, SReview::Schedule::Base::Speaker->new(name => $speaker, talk_object => $self);
		}
	}
	return $rv;
}

no Moose;
package SReview::Schedule::Yaml::Event;

use Moose;
use SReview::Schedule::Base;

extends 'SReview::Schedule::Base::Event';

has 'schedref' => (
	is => 'ro',
	isa => 'HashRef',
	required => 1,
);

sub _load_name {
	return shift->schedref->{name};
}

sub _load_talks {
	my $rv = [];
	my $self = shift;
	my $tz = $self->schedref->{timezone};
	foreach my $talk(@{$self->schedref->{talks}}) {
		push @$rv, $self->root_object->talk_type->new(schedref => $talk,
						 timezone => $self->timezone,
						 event_object => $self,
					 );
	}
	return $rv;
}

sub _load_timezone {
	my $self = shift;
	if(exists($self->schedref->{timezone})) {
		return DateTime::TimeZone->new(name => $self->schedref->{timezone});
	} else {
		return $self->SUPER::_load_timezone;
	}
}

no Moose;

package SReview::Schedule::Yaml;

use Moose;
use SReview::Schedule::Base;
use YAML::XS;

extends 'SReview::Schedule::Base';

sub _load_events {
	my $self = shift;
	my $yaml = Load($self->_get_raw);
	my %args = (
		schedref => $yaml,
		root_object => $self,
	);
	if($self->has_timezone) {
		$args{timezone} = $self->timezone;
	}
	return [$self->event_type->new(%args)];
}

sub _load_event_type {
	return "SReview::Schedule::Yaml::Event";
}

sub _load_talk_type {
	return "SReview::Schedule::Yaml::Talk";
}

sub _load_room_type {
	return "SReview::Schedule::Yaml::Room";
}

sub _load_track_type {
	return "SReview::Schedule::Yaml::Track";
}

no Moose;

1;
__END__

=head1 NAME

SReview::Schedule::Yaml - YAML schedule format for sreview-import

=head1 DESCRIPTION

This parser reads one event from a YAML document. It is selected with the
C<yaml> schedule format:

    $schedule_format = 'yaml';
    $schedule_options = {
        url => 'file:///srv/sreview/schedule.yaml',
    };

The YAML parser was written to provide a machine-readable schedule format
for situations where a full conference management system would be overkill.
No known implementation currently writes this format. If you need a format
that known conference management systems already produce, use Pentabarf XML
(the C<penta> parser) or its Wafer derivative (the C<wafer> parser).

The C<url> may be a local C<file://> URL or an HTTP(S) URL. A parser-level
C<timezone> option can be supplied as a fallback; the event-level
C<timezone> is the usual place to set it.

=head2 Top-level fields

=over 4

=item C<name> (required)

The event name. It must match the active C<event> configuration for the web
interface and dispatcher to process the talks.

=item C<timezone> (optional)

A L<DateTime::TimeZone> name, such as C<UTC> or C<Europe/Brussels>. It applies
to the event's start and end times. If omitted, the local timezone is used.

=item C<talks> (required)

An array of talk mappings.

=back

=head2 Talk fields

=over 4

=item C<title> (required)

The talk title.

=item C<starttime> (required)

The start time in C<YYYY-MM-DD HH:MM> form, interpreted in the event
timezone. Seconds are not accepted.

=item C<endtime> (optional)

The end time in the same form. If omitted, C<length_minutes> or the default
one-hour length is used.

=item C<length_minutes> (optional)

The talk length in minutes. Used when C<endtime> is absent. Defaults to 60.

=item C<id> (optional)

A stable upstream ID. This is the preferred field for re-import. If omitted,
the slug is used.

=item C<slug> (optional)

A stable URL and output filename component. If omitted, it is generated from
the title, truncated to 40 characters. Slugs are unique within an event.

=item C<room> (required)

A room mapping, described below. Use the mapping form.

=item C<track> (optional)

A track mapping, described below.

=item C<speakers> (optional)

An array of speaker names or speaker mappings.

=item C<subtitle> (optional)

The talk subtitle.

=item C<description> (optional)

The long description. It is used in output metadata and the released JSON.

=item C<flags> (optional)

A mapping of boolean talk flags, for example C<can_inject: true>. Flags are
merged into the current talk flags on re-import.

=item C<filtered> (optional)

Not implemented by this parser. Use the C<filtered> wrapper parser instead.

=back

=head2 Rooms

    room:
      name: main
      altname: main
      outputname: main

=over 4

=item C<name> (required)

The room name used by the schedule and web interface.

=item C<altname> (optional)

The alternate name used by C<sreview-detect> to match recording directories.
Defaults to the room's name.

=item C<outputname> (optional)

The name used in output paths when C<output_subdirs> includes the room output
name.

=back

A bare string room, such as C<room: main>, is not supported by the current
parser. Always use the mapping form.

=head2 Tracks

    track:
      name: main
      email: main-track@example.com
      id: main-track

=over 4

=item C<name> (required)

The track name.

=item C<email> (optional)

The track email. It is used as a notification recipient and copied to the
output metadata.

=item C<id> (optional)

A stable upstream ID. Without it, the track is matched by its slugified name.

=back

=head2 Speakers

    speakers:
      - name: Sammy Speaker
        email: sammy@example.com
        id: sammy
      - name: Alex Second
        id: alex

A speaker may be a mapping with C<name>, optional C<email>, and optional
C<id>, or a bare string for a name-only speaker. Set C<id> to give the
speaker a stable upstream ID; re-import then updates the existing speaker row
instead of creating a new one. Without C<id>, the speaker has no stable
upstream ID and cannot be matched on re-import.

!!! bug "YAML speaker IDs are ignored"

    The YAML parser does not currently expose a speaker `id`, so each import
    inserts a new speaker row even when the name and email are unchanged. The
    talk's speaker links remain correct, but the `speakers` table grows.

    [This bug is tracked here](https://salsa.debian.org/debconf-video-team/sreview/-/issues/29)

=head2 Complete example

    ---
    name: testevent
    timezone: UTC
    talks:
      - title: A quickstart talk
        slug: quickstart-talk
        id: quickstart-talk
        starttime: 2026-06-01 13:00
        length_minutes: 1
        room:
          name: main
          altname: main
          outputname: main
        description: A short synthetic talk for the SReview quickstart.
        speakers:
          - name: Sammy Speaker
            email: sammy@example.com

      - title: A second talk
        slug: second-talk
        id: second-talk
        starttime: 2026-06-01 13:15
        length_minutes: 1
        room:
          name: main
          altname: main
          outputname: main
        track:
          name: main
          email: main-track@example.com
          id: main
        subtitle: The second talk in the main room
        description: A second synthetic talk for the tutorial.
        flags:
          can_inject: true
        speakers:
          - name: Sammy Speaker
            email: sammy@example.com
          - name: Alex Second
            email: alex@example.com

=head2 Stable IDs and re-import

C<sreview-import> matches talks by upstream ID within the event. Set C<id> for
every talk whose title or slug might change. Without C<id>, the slug is the
upstream ID; without C<slug>, the slug is derived from the title. A changed
title can therefore make the importer treat a talk as new and mark the old
one C<ignored>.

Track C<id> values work the same way. Speaker C<id> values work the same way
too. Room names are matched by name; there is no room ID field in the YAML
format.

Flags are merged into the existing flag set on re-import. A flag removed from
the YAML file is not automatically cleared from the talk.

=head2 Known limitations

=over 4

=item *

The parser does not implement the C<filtered> attribute. Use
L<SReview::Schedule::Filtered> as a wrapper parser if filtering is needed.

=item *

C<extra_data> is not exposed by the YAML parser.

=item *

A bare string room or track is not supported. Use the mapping form.

=item *

The format defines only one event per document.

=item *

Start and end times have minute precision. They do not accept seconds or a
per-talk timezone.

=back

=head1 SEE ALSO

L<sreview-import>, L<SReview::Schedule::Base>, L<SReview::Schedule::Filtered>

=cut
