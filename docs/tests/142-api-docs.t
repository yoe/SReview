#!/usr/bin/perl -w
use strict;
use warnings;

use Mojo::Loader qw/data_section/;
use SReview::API;
use Test::More;
use YAML::XS qw/Load/;

my $yaml = data_section('SReview::API', 'api.yml');
ok(defined($yaml), 'SReview::API contains an OpenAPI specification');

my $spec = Load($yaml);
my @operations;
my $vaporware = 0;
my %controller_sources;

foreach my $path(sort keys %{$spec->{paths}}) {
	foreach my $method(sort keys %{$spec->{paths}{$path}}) {
		next unless $method =~ /^(get|post|put|patch|delete|head|options)$/;
		my $operation = $spec->{paths}{$path}{$method};
		push @operations, $operation;

		my $implemented = 0;
		my $to = $operation->{'x-mojo-to'};
		if(ref($to) eq 'HASH' && defined($to->{controller}) && defined($to->{action})) {
			my $file = 'lib/SReview/Web/Controller/' . ucfirst($to->{controller}) . '.pm';
			if(-f $file) {
				my $source = $controller_sources{$file};
				if(!defined($source)) {
					open(my $cfh, '<', $file) or die "Could not open $file: $!";
					$source = do { local $/; <$cfh> };
					close($cfh);
					$controller_sources{$file} = $source;
				}
				$implemented = $source =~ /^\s*sub\s+\Q$to->{action}\E\b/m ? 1 : 0;
			}
		}
		$vaporware++ unless $implemented;
	}
}

ok(scalar(@operations) > 0, 'OpenAPI specification contains operations');

open(my $docfh, '<', 'docs/developer/rest-api.md')
	or die "Could not open docs/developer/rest-api.md: $!";
my $document = do { local $/; <$docfh> };
close($docfh);

like($document, qr/Endpoints \(\d+ operations\)/, 'REST page has an endpoint count');

my $markers = () = $document =~ /\*\*Vaporware\*\*/g;
is($markers, $vaporware, 'exactly the unimplemented operations are marked vaporware');

if($vaporware) {
	like(
		$document,
		qr/\*\*Vaporware:\*\* $vaporware operations/,
		'REST page reports the current vaporware count'
	);
} else {
	unlike($document, qr/\*\*Vaporware/, 'REST page has no vaporware marker');
}

foreach my $operation(@operations) {
	my $id = $operation->{operationId};
	next unless defined($id);
	like($document, qr/\Q$id\E/, "operation $id is documented");
}

done_testing();
