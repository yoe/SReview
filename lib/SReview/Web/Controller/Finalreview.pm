package SReview::Web::Controller::Finalreview;

use Mojo::Base 'Mojolicious::Controller';
use Mojo::Collection 'c';

use SReview::Talk;
use SReview::Access qw/admin_for/;

sub view {
	my $c = shift;

	my $id = $c->stash("id");
	my $talk;
	$c->stash(adminspecial => 0);
	eval {
		if(defined($id)) {
			$talk = SReview::Talk->new(talkid => $id);
		} else {
			$talk = SReview::Talk->by_nonce($c->stash("nonce"));
		}
	};
	if($@) {
		$c->stash(error => $@);
		$c->render(variant => "error");
		return;
	}
	my $variant;
	my $nonce = $talk->nonce;
	if($talk->state eq "finalreview") {
		$variant = undef;
	} elsif(admin_for($c, $talk)) {
		$variant = undef;
		$c->stash(adminspecial => 1);
	} elsif($talk->state gt "finalreview" && $talk->state lt "done") {
		$variant = 'working';
	} elsif($talk->state ge 'remove' && $talk->state le 'removing') {
		$variant = 'working';
	} else {
		$variant = 'done';
	}
	$c->stash(talk => $talk);
	$c->stash(stylesheets => ['/review.css']);
	$c->render(variant => $variant);
}

sub update {
	my $c = shift;
	my $id = $c->stash("id");
	my $talk;

	$c->stash(stylesheets => ['/review.css']);
	eval {
		if(defined($id)) {
			$talk = SReview::Talk->new(talkid => $id);
		} else {
			$talk = SReview::Talk->by_nonce($c->stash("nonce"));
		}
	};
	if($@) {
		$c->stash(error => $@);
		$c->render(variant => "error");
		return;
	}
	$c->stash(talk => $talk);
	if(!admin_for($c, $talk) && $talk->state ne 'finalreview') {
		$c->stash(error => 'This talk is not currently available for final review. Please try again later!');
		$c->render(variant => 'error');
		return;
	}
	$talk->add_correction(serial => 0);
	if($c->param("serial") != $talk->corrections->{serial}) {
		$c->stash(error => 'This talk was updated (probably by someone else) since you last loaded it. Please reload the page, and try again.');
		$c->render(variant => 'error');
		return;
	}
	if(!defined($c->param("video_state"))) {
		$c->stash(error => 'Invalid submission data; missing parameter <tt>video_state</tt>.');
		$c->render(variant => "error");
		return;
	}
	if(defined($c->param("comment_text")) && length($c->param("comment_text")) > 0) {
		$talk->comment($c->param("comment_text"));
	}
	if($c->param("video_state") eq "ok") {
		$talk->state_done("finalreview");
		$c->render(variant => "done");
		return;
	}
	$talk->set_state("remove");
	$c->render(variant => "unpublish");
}

1;

__END__

=head1 NAME

SReview::Web::Controller::Finalreview - final-review page

=head1 DESCRIPTION

Renders and processes the final-review page reached through C</f/:nonce>.
The page approves the published video or reports a problem that sends the talk
back through removal and reprocessing.

=head1 ACTIONS

=head2 view

Load the talk by ID or nonce and select the appropriate final-review template
variant. Administrators can open the page outside the normal final-review
state; the page marks that case.

=head2 update

Process the final-review decision and state changes, and render the
confirmation or error variant. A submitted comment is not currently persisted.

=head1 BUGS

A final-review comment should be added to C<commentlog> before the state
change, so later reviewers can see it.

See L<issue 51|https://salsa.debian.org/debconf-video-team/sreview/-/issues/51>.

=head1 SEE ALSO

L<SReview::Talk>, L<SReview::Access>, L<SReview::Web>,
L<the final-review reference|https://lounge.grep.be/~wouter/sreview-docs/reference/web-ui/final-review/>

=cut
