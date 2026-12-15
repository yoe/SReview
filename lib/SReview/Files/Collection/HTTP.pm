package SReview::Files::Collection::HTTP;

use Moose;
use Carp;
use SReview::Files::Access::HTTP;

extends 'SReview::Files::Collection::Base';

has '+fileclass' => (
	default => 'SReview::Files::Access::HTTP',
);

sub add_file {
	croak "Creating files is not supported on an HTTP collection";
}

sub _probe_children {
	croak "Discovering children is not supported on an HTTP collection";
}

1;

__END__

=head1 NAME

SReview::Files::Collection::HTTP - read-only HTTP collection

=head1 DESCRIPTION

A collection of files fetched by URL. It cannot list children or create files; use HTTP::nginx::JSON for listing input directories.

=head1 SEE ALSO

L<SReview::Files::Access::Base>, L<SReview::Files::Collection::Base>, L<SReview::Files::Factory>

=cut
