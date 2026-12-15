package SReview::Web::Controller::Volunteer;

use Mojo::Base 'Mojolicious::Controller';

sub list {
	my $c = shift;
	my @talks;
	$c->dbh->begin_work;
	my $already = $c->dbh->prepare("SELECT nonce, title, id, state FROM talks WHERE reviewer = ? AND state <= 'preview'");
	my $new = $c->dbh->prepare("SELECT nonce, title, id, state FROM talks WHERE reviewer IS NULL AND state = 'preview'::talkstate LIMIT ? FOR UPDATE");
	my $claim = $c->dbh->prepare("UPDATE talks SET reviewer = ? WHERE id = ?");
	$already->execute($c->session->{id});
	my $count = $already->rows;
	if($count < 5) {
		$new->execute(5 - $count);
	}
	for(my $i = 0; $i < $count; $i++) {
		my $row = [ $already->fetchrow_array ];
		push @talks, $row;
	}
	for(my $i = 0; $i < $new->rows; $i++) {
		my $row = [ $new->fetchrow_array ];
		$claim->execute($c->session->{id}, $row->[2]);
		push @talks, $row;
	}
	$c->stash(talks => \@talks);
	$c->stash(layout => 'admin');
	$c->dbh->commit;
}

1;

__END__

=head1 NAME

SReview::Web::Controller::Volunteer - volunteer review queue

=head1 DESCRIPTION

Renders the volunteer review queue. The list action claims up to five
unassigned preview talks for the logged-in volunteer and includes talks already
assigned to that volunteer.

=head1 ACTIONS

=head2 list

Claim new preview talks and render the volunteer queue.

=head1 SEE ALSO

L<SReview::Web>, L<SReview::Talk>, L<SReview::Access>,
L<the volunteer workflow reference|https://lounge.grep.be/~wouter/sreview-docs/reference/web-ui/volunteer-workflow/>

=cut
