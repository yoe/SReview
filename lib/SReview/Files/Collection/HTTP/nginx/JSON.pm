package SReview::Files::Collection::HTTP::nginx::JSON;

use Moose;
use Mojo::UserAgent;
use DateTime::Format::Strptime;

extends 'SReview::Files::Collection::HTTP';

sub _probe_children {
	my $self = shift;
	my $ua = Mojo::UserAgent->new;
	my $baseurl = $self->baseurl;
	my $parser = DateTime::Format::Strptime->new(
		pattern => '%a, %d %b %Y %H:%M:%S %Z',
		locale => 'C',
		on_error => 'croak'
	);
	if(substr($baseurl, -1) ne "/") {
		$baseurl .= "/";
	}
	my $return = [];
	my $res = $ua->get($baseurl)->result;
	if($res->is_success) {
		foreach my $obj(@{$res->json}) {
			if($obj->{type} eq "directory") {
				foreach my $child(@{SReview::Files::Collection::HTTP::nginx::JSON->new(baseurl => join("/", $self->baseurl, $obj->{name}), download_verbose => $self->download_verbose)->children}) {
					push @$return, SReview::Files::Access::HTTP->new(baseurl => $self->baseurl, relname => join('/', $obj->{name}, $child->{relname}), mtime => $child->mtime);
				}
			} else {
				push @$return, SReview::Files::Access::HTTP->new(baseurl => $self->baseurl, relname => $obj->{name}, mtime => $parser->parse_datetime($obj->{mtime}), download_verbose => $self->download_verbose);
			}
		}
	}

	return $return;
}

__END__

=head1 NAME

SReview::Files::Collection::HTTP::nginx::JSON - HTTP collection with nginx JSON listings

=head1 DESCRIPTION

Discovers files through an nginx JSON autoindex response. It is read-only and does not create files.

=head1 SEE ALSO

L<SReview::Files::Access::Base>, L<SReview::Files::Collection::Base>, L<SReview::Files::Factory>

=cut
