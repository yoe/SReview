package SReview::Talk::Progress;

use Class::Type::Enum values => [qw(
	waiting
	scheduled
	running
	done
	failed
)];

use overload '<=>' => 'cmp', '++' => "incr", '--' => "decr";

sub incr {
	++${$_[0]};
}

sub decr {
	--${$_[0]};
}

1;

__END__

=head1 NAME

SReview::Talk::Progress - job progress enum

=head1 DESCRIPTION

C<SReview::Talk::Progress> is a L<Class::Type::Enum> class for the values of
the PostgreSQL C<jobstate> enum. The order is:

    waiting
    scheduled
    running
    done
    failed

The dispatcher selects talks whose progress is C<waiting> and marks the
selected talk C<scheduled> before it runs the state action. A long-running
action can set C<running>. When the action finishes, it sets C<done> on
success or C<failed> on failure. The dispatcher advances the talk state only
when progress is C<done>.

=head1 VALUES

=over

=item waiting

The talk is waiting for its configured state action. The dispatcher selects
this value.

=item scheduled

The dispatcher has selected the talk and is preparing to run or submit the
action.

=item running

The action is currently active.

=item done

The action finished successfully. The dispatcher can advance the state.

=item failed

The action failed. The talk does not advance automatically.

=back

=head1 METHODS

=head2 incr

Advance to the next progress value. Do not use this to skip from C<waiting>
to C<done>; follow the normal progress contract instead.

=head2 decr

Move back one progress value.

=head2 cmp

Compare two progress objects using the enum order. This is the implementation
behind the overloaded C<< <=> >> operator.

=head1 SEE ALSO

L<SReview::Talk>, L<SReview::Talk::State>, L<SReview::Talk::Progress/incr>,
L<SReview::Config::Common>
