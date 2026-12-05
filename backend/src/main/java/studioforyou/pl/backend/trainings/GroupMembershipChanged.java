package studioforyou.pl.backend.trainings;

import java.util.UUID;

/**
 * A participant joined or left a fixed group, or their automatic booking was switched on or off.
 * Published inside the transaction of the change.
 *
 * @param actorId the account that made the change
 */
public record GroupMembershipChanged(UUID groupId, UUID membershipId, UUID customerId, Change change, UUID actorId) {

	public enum Change {

		JOINED, LEFT, AUTO_BOOK_ON, AUTO_BOOK_OFF

	}

}
