package SReview::Access;

use Exporter;

@ISA = qw(Exporter);
@EXPORT_OK = qw(admin_for);

sub admin_for($$) {
	my $c = shift;
	my $talk = shift;

	if(exists($c->session->{admin})) {
		return 1;
	}
	if(exists($c->session->{id})) {
		my $st = $c->dbh->prepare("SELECT room FROM users WHERE id = ?");
		$st->execute($c->session->{id});
		my $row = $st->fetchrow_hashref;
		if($talk->roomid = $row->{room}) {
			return 1;
		}
	}
}

__END__

=head1 NAME

SReview::Access - authorization helpers for the web application

=head1 DESCRIPTION

C<SReview::Access> provides the administrator and room-scope checks used by
the web controllers. It is a small helper module, not a user-management API.

=head1 FUNCTIONS

=head2 admin_for($c, $talk)

Return true when the current session may administer the talk. A session with
the administrator flag always passes. Otherwise, a logged-in user passes when
the user's room matches the talk's room. Returns false when neither condition
matches.

The caller is a Mojolicious controller with a database handle and session;
the talk is an L<SReview::Talk> object.

=head1 SEE ALSO

L<SReview::Web>, L<SReview::Web::Controller::Review>,
L<SReview::Web::Controller::Finalreview>, L<SReview::Talk>
