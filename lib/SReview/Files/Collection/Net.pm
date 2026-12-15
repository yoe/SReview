package SReview::Files::Collection::Net;

use Moose;

extends 'SReview::Files::Collection::Base';

sub _probe_children {
        ...
}

no Moose;

1;

__END__

=head1 NAME

SReview::Files::Collection::Net - internal base for network collections

=head1 DESCRIPTION

Shared scaffolding for collection implementations that list and access files through a network service.

=head1 SEE ALSO

L<SReview::Files::Access::Base>, L<SReview::Files::Collection::Base>, L<SReview::Files::Factory>

=cut
