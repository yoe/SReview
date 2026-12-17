package SReview::Talk::State;

use Class::Type::Enum values => [qw(
	waiting_for_files
	cutting
	generating_previews
	notification
	preview
	transcoding
	fixuping
	uploading
	publishing
	notify_final
	finalreview
	announcing
	transcribing
	syncing
	done
	injecting
	remove
	removing
	broken
	needs_work
	lost
	ignored
	uninteresting
)];


use overload '<=>' => 'cmp', '++' => "incr", '--' => "decr";

sub incr {
	if($_[0] eq "injecting") {
		${$_[0]} = $_[0]->sym_to_ord->{generating_previews};
	} else {
		++${$_[0]};
	}
}

sub decr {
	--${$_[0]};
}

1;

__END__

=head1 NAME

SReview::Talk::State - talk workflow state enum

=head1 DESCRIPTION

C<SReview::Talk::State> is a L<Class::Type::Enum> class for the values of the
PostgreSQL C<talkstate> enum. The order of the values is significant: state
comparisons in Perl and SQL use that order, and the database C<state_next>
function advances to the next state.

The normal pipeline order is:

    waiting_for_files
    cutting
    generating_previews
    notification
    preview
    transcoding
    fixuping
    uploading
    publishing
    notify_final
    finalreview
    announcing
    transcribing
    syncing
    done

The remaining values cover injection, removal, and problem or administrative
states:

    injecting
    remove
    removing
    broken
    needs_work
    lost
    ignored
    uninteresting

C<broken> and later values are used by problem-state queries. Keep the
database enum, this class, and the state-machine reference in sync when
adding, removing, or reordering a state.

=head1 VALUES

The values are defined in the order shown above. See the state-machine
reference for the meaning and transitions of each state.

=over

=item waiting_for_files

=item cutting

=item generating_previews

=item notification

=item preview

=item transcoding

=item fixuping

=item uploading

=item publishing

=item notify_final

=item finalreview

=item announcing

=item transcribing

=item syncing

=item done

=item injecting

=item remove

=item removing

=item broken

=item needs_work

=item lost

=item ignored

=item uninteresting

=back

=head1 METHODS

=head2 incr

Advance to the next state. C<injecting> is a special case: it advances to
C<generating_previews> rather than to C<remove>.

=head2 decr

Move back one state.

=head2 cmp

Compare two state objects using the enum order. This is the implementation
behind the overloaded C<< <=> >> operator.

=head1 SEE ALSO

L<SReview::Talk>, L<SReview::Talk::Progress>,
L<SReview::Talk::State/incr>, L<SReview::Config::Common>
