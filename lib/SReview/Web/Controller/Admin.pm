package SReview::Web::Controller::Admin;

use Mojo::Base 'Mojolicious::Controller';
use Mojo::Collection 'c';

sub main {
	my $c = shift;
	my $st;
	my $talks = ();
	my $room;
	my $lastroom = '';

	if(defined($c->session->{room})) {
		$st = $c->dbh->prepare('SELECT nonce, room, name, starttime, speakers, state FROM talk_list WHERE eventid = ? AND roomid = ? ORDER BY starttime');
		$st->execute($c->eventid, $c->session->{room});
	} else {
		$st = $c->dbh->prepare('SELECT nonce, room, name, starttime, speakers, state FROM talk_list WHERE eventid = ? ORDER BY room, starttime');
		$st->execute($c->eventid);
	}
	while(my $row = $st->fetchrow_hashref("NAME_lc")) {
		if ($row->{'room'} ne $lastroom) {
			if(defined($room)) {
				push @$talks, c($lastroom => $room);
			}
			$room = [];
		}
		$lastroom = $row->{'room'};
		next unless defined($row->{nonce});
		push @$room, [$row->{'starttime'} . ': ' . $row->{'name'} . ' by ' . $row->{'speakers'} . ' (' . $row->{'state'} . ')' => $row->{'nonce'}];
	}
	if(defined($room)) {
		push @$talks, c($lastroom => $room);
	}
	$c->stash(email => $c->session->{email});
	$c->stash(talks => $talks);
	$c->render;
}

1;

__END__

=head1 NAME

SReview::Web::Controller::Admin - legacy administrator talk list

=head1 DESCRIPTION

Renders the legacy administrator talk list, grouped by room. If the session
has a room restriction, only talks in that room are included.

=head1 ACTIONS

=head2 main

Load the event's talks from C<talk_list>, group them by room, and render the
administrator template.

=head1 SEE ALSO

L<SReview::Web>, L<SReview::Web::Controller::Review>,
L<SReview::Talk>

=cut
