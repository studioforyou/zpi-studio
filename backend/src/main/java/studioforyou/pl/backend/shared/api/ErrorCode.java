package studioforyou.pl.backend.shared.api;

import org.springframework.http.HttpStatus;

/**
 * API error codes, each with the HTTP status it is returned with.
 */
public enum ErrorCode {

	MALFORMED_REQUEST(HttpStatus.BAD_REQUEST),
	VALIDATION_FAILED(HttpStatus.BAD_REQUEST),
	UNAUTHENTICATED(HttpStatus.UNAUTHORIZED),
	ACCESS_DENIED(HttpStatus.FORBIDDEN),
	ACCOUNT_NOT_FOUND(HttpStatus.FORBIDDEN),
	NOT_FOUND(HttpStatus.NOT_FOUND),
	INVITATION_NOT_FOUND(HttpStatus.NOT_FOUND),
	INVITATION_EXPIRED(HttpStatus.GONE),
	INVITATION_ALREADY_USED(HttpStatus.GONE),
	METHOD_NOT_ALLOWED(HttpStatus.METHOD_NOT_ALLOWED),
	VERSION_CONFLICT(HttpStatus.CONFLICT),
	SETTLEMENT_EXISTS(HttpStatus.CONFLICT),
	SETTLEMENT_SOURCE_CHANGED(HttpStatus.CONFLICT),
	SETTLEMENT_OPERATION_CONFLICT(HttpStatus.CONFLICT),
	SETTLEMENT_AMOUNT_CONFLICT(HttpStatus.CONFLICT),
	PAYOUT_ALREADY_REVERSED(HttpStatus.CONFLICT),
	ACCOUNT_ALREADY_EXISTS(HttpStatus.CONFLICT),
	UNSUPPORTED_MEDIA_TYPE(HttpStatus.UNSUPPORTED_MEDIA_TYPE),
	INTERNAL_ERROR(HttpStatus.INTERNAL_SERVER_ERROR),
	EMAIL_NOT_SENT(HttpStatus.BAD_GATEWAY),

	// identity: account management by administrators
	/** The account's status does not allow the change, e.g. suspending an account that is not active. */
	ACCOUNT_STATUS_CONFLICT(HttpStatus.CONFLICT),
	/** Administrators cannot suspend or close their own account. */
	OWN_ACCOUNT_CHANGE(HttpStatus.UNPROCESSABLE_CONTENT),

	// customer
	CUSTOMER_NOT_ACTIVE(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The trainer already has an active assignment to the participant. */
	TRAINER_ALREADY_ASSIGNED(HttpStatus.CONFLICT),
	/** The staff member's account does not have the TRAINER role. */
	STAFF_NOT_TRAINER(HttpStatus.UNPROCESSABLE_CONTENT),

	// trainings: trainee cards
	/** The participant has not shared their health data with the trainer. */
	HEALTH_DATA_NOT_SHARED(HttpStatus.FORBIDDEN),

	// documents
	DOCUMENT_ALREADY_ACCEPTED(HttpStatus.CONFLICT),
	/** A required document cannot be withdrawn by the participant, only an optional consent. */
	DOCUMENT_REVOCATION_NOT_ALLOWED(HttpStatus.UNPROCESSABLE_CONTENT),

	// staff
	/** The staff member already has availability on that day at an overlapping time. */
	AVAILABILITY_OVERLAP(HttpStatus.CONFLICT),

	// offering
	PASS_VARIANT_ALREADY_EXISTS(HttpStatus.CONFLICT),
	PASS_PRODUCT_ARCHIVED(HttpStatus.UNPROCESSABLE_CONTENT),
	PASS_VARIANT_INACTIVE(HttpStatus.UNPROCESSABLE_CONTENT),
	SERVICE_TYPE_UNAVAILABLE(HttpStatus.UNPROCESSABLE_CONTENT),

	// membership
	PASS_AUDIENCE_MISMATCH(HttpStatus.UNPROCESSABLE_CONTENT),
	PASS_NOT_USABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	PASS_ENTRIES_EXHAUSTED(HttpStatus.UNPROCESSABLE_CONTENT),
	MAKEUP_CREDIT_NOT_AVAILABLE(HttpStatus.CONFLICT),
	MAKEUP_CREDIT_NOT_USABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	/** A make-up policy linked to a product does not exist or is inactive. */
	MAKEUP_POLICY_UNAVAILABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	PASS_SERVICE_MISMATCH(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The product does not allow suspension, or the suspension breaks its rules. */
	PASS_SUSPENSION_NOT_ALLOWED(HttpStatus.UNPROCESSABLE_CONTENT),

	// payments
	/** The order is not waiting for a payment, e.g. it has already been paid. */
	ORDER_NOT_PAYABLE(HttpStatus.UNPROCESSABLE_CONTENT),

	// booking: client group-class participation
	EVENT_NOT_BOOKABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	BOOKING_NOT_OPEN(HttpStatus.UNPROCESSABLE_CONTENT),
	BOOKING_CLOSED(HttpStatus.UNPROCESSABLE_CONTENT),
	CLASS_FULL(HttpStatus.CONFLICT),
	CUSTOMER_SCHEDULE_CONFLICT(HttpStatus.CONFLICT),
	AGE_RESTRICTION(HttpStatus.UNPROCESSABLE_CONTENT),
	GROUP_MEMBERSHIP_REQUIRED(HttpStatus.UNPROCESSABLE_CONTENT),
	REQUIRED_DOCUMENTS_MISSING(HttpStatus.UNPROCESSABLE_CONTENT),
	NO_ELIGIBLE_PASS(HttpStatus.UNPROCESSABLE_CONTENT),
	CANCELLATION_NOT_ALLOWED(HttpStatus.UNPROCESSABLE_CONTENT),
	FREE_CANCELLATION_EXPIRED(HttpStatus.UNPROCESSABLE_CONTENT),
	EVENT_ALREADY_STARTED(HttpStatus.UNPROCESSABLE_CONTENT),
	RESERVATION_NOT_ACTIVE(HttpStatus.UNPROCESSABLE_CONTENT),
	CANCELLATION_TERMS_UNAVAILABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	CANCELLATION_CONSEQUENCE_CHANGED(HttpStatus.CONFLICT),
	DISPUTE_ALREADY_REPORTED(HttpStatus.CONFLICT),
	DISPUTE_RESOLVED(HttpStatus.UNPROCESSABLE_CONTENT),
	DISPUTE_WINDOW_CLOSED(HttpStatus.UNPROCESSABLE_CONTENT),
	PERSONAL_SESSION_NOT_HELD(HttpStatus.UNPROCESSABLE_CONTENT),
	PERSONAL_SESSION_NOT_CONFIRMED(HttpStatus.UNPROCESSABLE_CONTENT),
	/** Another administrator has already decided on the dispute. */
	DISPUTE_ALREADY_RESOLVED(HttpStatus.CONFLICT),
	/** The chosen decision does not fit the session's funding, e.g. a make-up credit from an unlimited pass. */
	DISPUTE_RESOLUTION_UNAVAILABLE(HttpStatus.UNPROCESSABLE_CONTENT),

	// booking: attendance
	/** Attendance is recorded only once the event has started. */
	ATTENDANCE_NOT_OPEN(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The trainer's time to record attendance is over; an administrator corrects it from then on. */
	ATTENDANCE_CLOSED(HttpStatus.UNPROCESSABLE_CONTENT),
	/** A cancelled event has no attendance to record. */
	EVENT_CANCELLED(HttpStatus.UNPROCESSABLE_CONTENT),
	// booking: waiting list of a full group class
	/** The participant already has an active reservation for the class. */
	ALREADY_RESERVED(HttpStatus.CONFLICT),
	/** The class still has free places, so the participant books one instead of waiting. */
	CLASS_NOT_FULL(HttpStatus.CONFLICT),
	WAITLIST_DISABLED(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The participant is no longer waiting: they got a place or the entry was closed. */
	WAITLIST_ENTRY_NOT_WAITING(HttpStatus.UNPROCESSABLE_CONTENT),
	/** No place is offered to the participant to confirm. */
	WAITLIST_ENTRY_NOT_OFFERED(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The time to confirm the offered place has run out; it goes to the next participant. */
	WAITLIST_OFFER_EXPIRED(HttpStatus.CONFLICT),
	// booking: places booked by administrators
	/**
	 * The class is full or the participant does not meet a requirement the administrator has not
	 * confirmed overriding; the {@code issues} property lists all of them.
	 */
	BOOKING_OVERRIDE_REQUIRED(HttpStatus.CONFLICT),

	// scheduling: rooms and the service types allowed in them
	RESOURCE_NAME_ALREADY_USED(HttpStatus.CONFLICT),
	RESOURCE_PARENT_INVALID(HttpStatus.UNPROCESSABLE_CONTENT),

	// scheduling: events, recurring series and their staff and resources
	/** A room is already taken at that time. */
	RESOURCE_CAPACITY_EXCEEDED(HttpStatus.CONFLICT),
	/** A staff member already runs another event at that time or is on approved leave. */
	STAFF_SCHEDULE_CONFLICT(HttpStatus.CONFLICT),
	RESOURCE_UNAVAILABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	STAFF_UNAVAILABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	SERVICE_NOT_ALLOWED_IN_ROOM(HttpStatus.UNPROCESSABLE_CONTENT),
	EVENT_NOT_EDITABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	SUBSTITUTION_ALREADY_REQUESTED(HttpStatus.CONFLICT),
	SUBSTITUTION_NOT_OPEN(HttpStatus.CONFLICT),
	SUBSTITUTION_NOT_ELIGIBLE(HttpStatus.CONFLICT),
	SUBSTITUTION_ALREADY_DECIDED(HttpStatus.CONFLICT),

	// identity: roles and permissions of accounts
	ROLE_ALREADY_GRANTED(HttpStatus.CONFLICT),
	PERMISSION_OVERRIDE_EXISTS(HttpStatus.CONFLICT),
	UNKNOWN_ROLE(HttpStatus.UNPROCESSABLE_CONTENT),
	UNKNOWN_PERMISSION(HttpStatus.UNPROCESSABLE_CONTENT),
	LAST_ACTIVE_ADMIN(HttpStatus.UNPROCESSABLE_CONTENT),

	// communication: conversations and messages
	CONVERSATION_ALREADY_EXISTS(HttpStatus.CONFLICT),
	CONVERSATION_READ_ONLY(HttpStatus.UNPROCESSABLE_CONTENT),
	CONVERSATION_STILL_ACTIVE(HttpStatus.UNPROCESSABLE_CONTENT),
	RECIPIENT_WITHOUT_ACCOUNT(HttpStatus.UNPROCESSABLE_CONTENT),

	// files: uploaded files, e.g. message attachments
	/** A file, or the whole request, is larger than allowed. */
	FILE_TOO_LARGE(HttpStatus.CONTENT_TOO_LARGE),
	/** The file's content is not one of the allowed types, whatever its name says. */
	FILE_TYPE_NOT_ALLOWED(HttpStatus.UNPROCESSABLE_CONTENT),

	// staff: leave and unavailability
	/** The staff member already has requested or approved time off in that period. */
	TIME_OFF_OVERLAP(HttpStatus.CONFLICT),
	/** The request was already approved, rejected or cancelled. */
	TIME_OFF_ALREADY_DECIDED(HttpStatus.CONFLICT),
	/** The time off is rejected, cancelled or already over. */
	TIME_OFF_NOT_CANCELLABLE(HttpStatus.UNPROCESSABLE_CONTENT),
	// communication: announcements
	/** Nobody would get the announcement, e.g. an empty group or no one with the marketing consent. */
	ANNOUNCEMENT_NO_RECIPIENTS(HttpStatus.UNPROCESSABLE_CONTENT),
	/** Another announcement template already has this name, regardless of letter case. */
	ANNOUNCEMENT_TEMPLATE_NAME_ALREADY_USED(HttpStatus.CONFLICT),

	// trainings: fixed groups
	/** Another active group already has this name, regardless of letter case. */
	TRAINING_GROUP_NAME_ALREADY_USED(HttpStatus.CONFLICT),
	/** The group is inactive: reactivate it before changing its members or classes. */
	TRAINING_GROUP_INACTIVE(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The participant already belongs to the group. */
	ALREADY_GROUP_MEMBER(HttpStatus.CONFLICT),
	/** The series is of another kind of classes than the group. */
	SERIES_SERVICE_MISMATCH(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The series has ended, so it can no longer become classes of a group. */
	SERIES_ENDED(HttpStatus.UNPROCESSABLE_CONTENT),
	/** The series already belongs to another group; unlink it there first. */
	SERIES_IN_OTHER_GROUP(HttpStatus.CONFLICT);

	private final HttpStatus status;

	ErrorCode(HttpStatus status) {
		this.status = status;
	}

	public HttpStatus getStatus() {
		return this.status;
	}

}
