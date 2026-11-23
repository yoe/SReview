package SReview::Web::Controller::Volunteer;

use Mojo::Base 'Mojolicious::Controller';

sub skip_user_id {
	my $c = shift;
	my $email = $c->srconfig->get('volunteer_skip_user');
	return undef unless defined($email);
	my $st = $c->dbh->prepare("SELECT id FROM users WHERE email = ?");
	$st->execute($email);
	return undef unless $st->rows == 1;
	return ($st->fetchrow_array)[0];
}

sub list {
	my $c = shift;
	my @talks;
	my $skip_user = $c->skip_user_id;
	my $dbh = $c->dbh;
	$dbh->begin_work;
	eval {
		my $already = $dbh->prepare("SELECT nonce, title, id, state FROM talks WHERE reviewer = ? AND state <= 'preview' ORDER BY state DESC, id");
		my $new = $dbh->prepare("SELECT nonce, title, id, state FROM talks WHERE reviewer IS NULL AND state = 'preview'::talkstate LIMIT ? FOR UPDATE SKIP LOCKED");
		my $inactive = $dbh->prepare("SELECT talks.nonce, talks.title, talks.id, talks.state FROM talks JOIN users ON talks.reviewer = users.id WHERE talks.state = 'preview'::talkstate AND users.id <> ? AND users.id IS DISTINCT FROM ? AND users.last_seen < now() - ?::interval LIMIT ? FOR UPDATE OF talks SKIP LOCKED");
		my $claim = $dbh->prepare("UPDATE talks SET reviewer = ? WHERE id = ?");
		$already->execute($c->session->{id});
		my $count = 0;
		while(my @row = $already->fetchrow_array) {
			push @talks, [ @row ];
			# talks that are being re-cut do not take up a slot
			$count++ if $row[3] eq 'preview';
		}
		my @claimed;
		if($count < 5) {
			$new->execute(5 - $count);
			push @claimed, @{$new->fetchall_arrayref};
		}
		my $release_after = $c->srconfig->get('volunteer_release_after');
		if($count + scalar(@claimed) < 5 && defined($release_after)) {
			$inactive->execute($c->session->{id}, $skip_user, $release_after, 5 - $count - scalar(@claimed));
			push @claimed, @{$inactive->fetchall_arrayref};
		}
		foreach my $row(@claimed) {
			$claim->execute($c->session->{id}, $row->[2]);
			push @talks, $row;
		}
		$dbh->commit;
		1;
	} or do {
		my $err = $@;
		eval { $dbh->rollback };
		die $err;
	};
	$c->stash(talks => \@talks);
	$c->stash(can_skip => defined($skip_user) ? 1 : 0);
	$c->stash(layout => 'admin');
}

sub skip {
	my $c = shift;
	my $skip_user = $c->skip_user_id;
	if(!defined($skip_user)) {
		$c->res->code(403);
		return $c->render(text => "Skipping talks is not enabled");
	}
	my $st = $c->dbh->prepare("UPDATE talks SET reviewer = ? WHERE id = ? AND reviewer = ? AND state = 'preview'");
	$st->execute($skip_user, $c->stash('talk'), $c->session->{id});
	if($st->rows == 0) {
		$c->flash(msg => "This talk is no longer assigned to you, or is not waiting for review.");
	}
	$c->redirect_to('/volunteer/list');
}

1;

__END__

=head1 NAME

SReview::Web::Controller::Volunteer - volunteer review queue

=head1 DESCRIPTION

Renders the volunteer review queue. The list action claims up to five
unassigned preview talks for the logged-in volunteer and includes talks already
assigned to that volunteer, whatever their state up to preview. When no
unassigned talks are left, it takes over preview talks of users who were not
seen for C<volunteer_release_after>.

=head1 ACTIONS

=head2 list

Claim new preview talks and render the volunteer queue.

=head2 skip

Assign a preview talk of the logged-in volunteer to C<volunteer_skip_user>.

=head1 SEE ALSO

L<SReview::Web>, L<SReview::Talk>, L<SReview::Access>,
L<the volunteer workflow reference|https://lounge.grep.be/~wouter/sreview-docs/reference/web-ui/volunteer-workflow/>

=cut
