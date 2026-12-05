#!/usr/bin/perl -w
use strict;
use warnings;

use Test::More;
use File::Find;
use Pod::Checker;

my @files;
find(
	{
		wanted => sub {
			return unless -f $_;
			return unless /\.pm\z/ || m{(?:^|/)scripts/sreview-[^/]+\z};
			push @files, $File::Find::name;
		},
		no_chdir => 1,
	},
	'lib',
	'scripts',
);

foreach my $file(sort @files) {
	open(my $fh, '<', $file) or die "Could not open $file: $!";
	my $content = do { local $/; <$fh> };
	close($fh);

	next unless $content =~ /^=[A-Za-z]/m;

	my $output = '';
	my $checker = Pod::Checker->new(-warnings => 1);

	{
		local *STDERR;
		open(STDERR, '>', \$output) or die "Could not capture Pod::Checker output: $!";
		$checker->parse_file($file);
	}

	my $errors = $checker->num_errors;
	my $warnings = $checker->num_warnings;

	ok($errors == 0 && $warnings == 0, "$file has valid POD")
		or diag($output);
}

done_testing();
