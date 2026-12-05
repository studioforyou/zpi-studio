package studioforyou.pl.backend.booking.internal;

import java.time.Clock;

import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.event.TransactionalEventListener;

import studioforyou.pl.backend.trainings.GroupMembershipChanged;
import studioforyou.pl.backend.trainings.TrainingGroupChanged;

/**
 * Reacts to changes of fixed groups. Someone who leaves a group loses its automatic places in the
 * transaction of leaving. A new member, a member whose automatic booking was switched on and a
 * changed group are booked right after the change is committed, each place in its own
 * transaction, so the administrator sees the result at once; the periodic run catches up on
 * anything left over.
 */
@Component
class GroupAutoBookingTriggers {

	private final GroupAutoBookingService autoBooking;

	private final Clock clock = Clock.systemUTC();

	GroupAutoBookingTriggers(GroupAutoBookingService autoBooking) {
		this.autoBooking = autoBooking;
	}

	@EventListener(condition = "#event.change().name() == 'LEFT'")
	@Transactional(propagation = Propagation.MANDATORY)
	void cancelAfterLeaving(GroupMembershipChanged event) {
		this.autoBooking.cancelAfterLeaving(event.groupId(), event.customerId(), event.actorId(), this.clock.instant());
	}

	@TransactionalEventListener(condition = "#event.change().name() == 'JOINED' or #event.change().name() == 'AUTO_BOOK_ON'")
	void bookMember(GroupMembershipChanged event) {
		this.autoBooking.bookGroup(event.groupId(), this.clock.instant());
	}

	@TransactionalEventListener
	void bookGroup(TrainingGroupChanged event) {
		if (event.groupId() == null) {
			this.autoBooking.bookDue(this.clock.instant());
		}
		else {
			this.autoBooking.bookGroup(event.groupId(), this.clock.instant());
		}
	}

}
