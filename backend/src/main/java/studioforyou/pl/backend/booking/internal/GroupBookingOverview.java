package studioforyou.pl.backend.booking.internal;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import io.swagger.v3.oas.annotations.media.Schema;
import org.jspecify.annotations.Nullable;

/**
 * Where the automatic booking of a fixed group stands: every current and future member on every
 * class of the group within its horizon.
 *
 * @param bookUntil classes starting before this moment are within the horizon
 */
@Schema(name = "TrainingGroupAutoBooking", description = "Members of a fixed group on the group's classes within its "
		+ "booking horizon.")
record GroupBookingOverview(UUID trainingGroupId, boolean isActive, int autoBookWeeks, Instant bookUntil,
		@Schema(description = "The group's classes within the horizon, earliest first, cancelled ones included.")
		List<ClassView> classes,
		@Schema(description = "Current and future members, in the order they joined.") List<MemberRow> members) {

	@Schema(name = "TrainingGroupAutoBookingClass")
	record ClassView(UUID eventId, @Nullable String title, Instant startsAt,
			@Schema(description = "SCHEDULED, COMPLETED or CANCELLED.") String status, @Nullable Integer capacity,
			@Schema(description = "Active reservations, of members and others.") int booked) {
	}

	@Schema(name = "TrainingGroupAutoBookingMember")
	record MemberRow(UUID membershipId, UUID customerId, String firstName, String lastName, boolean autoBook,
			LocalDate joinedOn, @Schema(description = "One per class, in the order of classes.") List<CellView> cells) {
	}

	@Schema(name = "TrainingGroupAutoBookingCell")
	record CellView(UUID eventId,
			@Schema(description = "BOOKED; MISSING: to be booked automatically but not booked yet, see reason; "
					+ "CANCELLED: the member cancelled the class since joining and is not booked again; NOT_BOOKED: "
					+ "automatic booking is off; NOT_MEMBER: not a member on the class's date; CLASS_CANCELLED.")
			String state,
			@Schema(description = "How a BOOKED place was booked: SELF, GUARDIAN, STAFF, WAITLIST or GROUP_AUTO.")
			@Nullable String source,
			@Schema(description = "Why a MISSING place is not booked: CLASS_FULL, NO_ELIGIBLE_PASS, "
					+ "REQUIRED_DOCUMENTS_MISSING, AGE_RESTRICTION, SERVICE_TYPE_UNAVAILABLE, CUSTOMER_NOT_ACTIVE, or "
					+ "PENDING when the next run will book it.") @Nullable String reason) {
	}

	@Schema(name = "TrainingGroupAutoBookingSummary", description = "How many members of an active group are missing "
			+ "from its classes within the horizon.")
	record Summary(UUID trainingGroupId, @Schema(description = "Members missing from at least one class.") int membersMissing,
			@Schema(description = "Places members are missing from.") int missingPlaces) {
	}

}
