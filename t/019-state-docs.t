#!/usr/bin/perl -w
use strict;
use warnings;

use Test::More;
use SReview::Talk::State;
use SReview::Talk::Progress;

my $states = SReview::Talk::State->new('waiting_for_files')->sym_to_ord;
my $progress = SReview::Talk::Progress->new('waiting')->sym_to_ord;

open(my $fh, '<', 'docs/reference/state-machine.md')
	or die "Could not open docs/reference/state-machine.md: $!";
my $document = do { local $/; <$fh> };
close($fh);

foreach my $state(sort keys %{$states}) {
	like($document, qr/\b\Q$state\E\b/, "state $state is documented");
}

foreach my $state(sort keys %{$progress}) {
	like($document, qr/\b\Q$state\E\b/, "progress state $state is documented");
}

done_testing();
