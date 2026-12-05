package studioforyou.pl.backend.booking;

import java.time.Instant;

/**
 * The automatic booking of fixed-group members on the group's classes. Each member with automatic
 * booking is booked on every class of an active group that starts within the group's horizon and
 * falls within the membership, on their first eligible pass. A class the member cancelled after
 * joining is not booked again. A member who cannot be booked now, e.g. without a usable pass or on
 * a full class, is tried again on the next run. The notification job runs it every few minutes;
 * changes of a group or its members book its members right away.
 */
public interface GroupAutoBooking {

	/**
	 * Books every member missing from a class due at {@code now}.
	 *
	 * @return how many places were booked
	 */
	int bookDue(Instant now);

}
