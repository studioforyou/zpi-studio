package studioforyou.pl.backend.booking.internal;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;

import org.jspecify.annotations.Nullable;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

import studioforyou.pl.backend.audit.AuditLog;
import studioforyou.pl.backend.booking.GroupAutoBooking;
import studioforyou.pl.backend.booking.internal.ParticipationRules.Terms;
import studioforyou.pl.backend.booking.internal.ReservationStore.Reservation;
import studioforyou.pl.backend.booking.internal.WaitlistStore.WaitlistEntry;
import studioforyou.pl.backend.configuration.BookingPolicies;
import studioforyou.pl.backend.configuration.StudioSettings;
import studioforyou.pl.backend.customer.CustomerProfiles;
import studioforyou.pl.backend.customer.CustomerProfiles.ProfileDetails;
import studioforyou.pl.backend.membership.BookingEntitlements;
import studioforyou.pl.backend.membership.BookingEntitlements.EligiblePass;
import studioforyou.pl.backend.scheduling.GroupClassSchedule;
import studioforyou.pl.backend.scheduling.GroupClassSchedule.Occurrence;
import studioforyou.pl.backend.scheduling.GroupClassSeries;
import studioforyou.pl.backend.scheduling.GroupClassSeries.GroupClass;
import studioforyou.pl.backend.shared.api.ApiException;
import studioforyou.pl.backend.shared.api.ErrorCode;
import studioforyou.pl.backend.trainings.TrainingGroups;
import studioforyou.pl.backend.trainings.TrainingGroups.Group;
import studioforyou.pl.backend.trainings.TrainingGroups.Membership;

/**
 * Books the members of fixed groups on the group's classes (#109), and shows administrators where
 * that did not work and why.
 * <p>
 * A plan crosses the classes of active groups starting within each group's horizon with the
 * groups' memberships. A member with automatic booking who is a member on the class's date, has
 * no active place on it and has not cancelled it since joining is missing from it. Each missing
 * place is booked in its own transaction on the rules of a booking by the studio: the booking
 * window does not apply, but the class must have a free place and the participant must meet every
 * requirement and have an eligible pass, the first one in membership's order. The account that
 * added the member is recorded as the one who booked it. Lock order is that of self-service:
 * occurrence, reservations, waiting-list entries, then passes.
 */
@Service
class GroupAutoBookingService implements GroupAutoBooking {

	private static final Logger log = LoggerFactory.getLogger(GroupAutoBookingService.class);

	static final String SOURCE = "GROUP_AUTO";

	static final String BOOKED = "RESERVATION_BOOKED_FOR_GROUP";

	static final String CANCELLED = "RESERVATION_CANCELLED_GROUP_LEFT";

	/** {@code reservation.cancel_kind} of a place the studio cancelled, here because its member left the group. */
	static final String STUDIO_KIND = "STUDIO";

	private static final String MODULE = "booking";

	private static final String ENTITY_TYPE = "reservation";

	private final TrainingGroups groups;

	private final GroupClassSeries classes;

	private final GroupClassSchedule schedule;

	private final ReservationStore reservations;

	private final WaitlistStore waitlist;

	private final WaitlistPromotion promotion;

	private final ParticipationRules rules;

	private final CustomerProfiles customers;

	private final BookingEntitlements entitlements;

	private final StudioSettings studio;

	private final AuditLog auditLog;

	private final JdbcClient jdbc;

	private final TransactionTemplate ownTransaction;

	private final Clock clock = Clock.systemUTC();

	GroupAutoBookingService(TrainingGroups groups, GroupClassSeries classes, GroupClassSchedule schedule,
			ReservationStore reservations, WaitlistStore waitlist, WaitlistPromotion promotion, ParticipationRules rules,
			CustomerProfiles customers, BookingEntitlements entitlements, StudioSettings studio, AuditLog auditLog,
			JdbcClient jdbc, PlatformTransactionManager transactions) {
		this.groups = groups;
		this.classes = classes;
		this.schedule = schedule;
		this.reservations = reservations;
		this.waitlist = waitlist;
		this.promotion = promotion;
		this.rules = rules;
		this.customers = customers;
		this.entitlements = entitlements;
		this.studio = studio;
		this.auditLog = auditLog;
		this.jdbc = jdbc;
		this.ownTransaction = new TransactionTemplate(transactions);
		this.ownTransaction.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
	}

	@Override
	public int bookDue(Instant now) {
		return book(this.groups.findActive(), now);
	}

	/** Books the members missing from the classes of one group, when it is active. */
	int bookGroup(UUID groupId, Instant now) {
		return book(this.groups.find(groupId).filter(Group::active).map(List::of).orElse(List.of()), now);
	}

	private int book(List<Group> groups, Instant now) {
		int booked = 0;
		for (Cell cell : plan(groups, now).missing()) {
			try {
				Boolean done = this.ownTransaction.execute((status) -> bookMissing(cell, now));
				if (Boolean.TRUE.equals(done)) {
					booked++;
				}
			}
			catch (RuntimeException ex) {
				log.warn("Could not book group member {} on class {}", cell.membership().customerId(),
						cell.groupClass().id(), ex);
			}
		}
		return booked;
	}

	/**
	 * Books one missing place, checking again under the occurrence lock that the member is still
	 * missing from the class and can be booked.
	 *
	 * @return whether the place was booked
	 */
	private boolean bookMissing(Cell cell, Instant now) {
		UUID customerId = cell.membership().customerId();
		Occurrence event;
		try {
			event = this.schedule.lockIncludingPrivate(cell.groupClass().id());
		}
		catch (ApiException ex) {
			return false;
		}
		if (StaffBookingService.bookableReason(event, now) != null
				|| !cell.membership().groupId().equals(event.trainingGroupId())) {
			return false;
		}
		Membership membership = this.groups.findMemberships(List.of(cell.membership().groupId()), this.studio.today())
			.stream()
			.filter(current -> current.id().equals(cell.membership().id()))
			.findFirst()
			.orElse(null);
		LocalDate date = LocalDate.ofInstant(event.startsAt(), this.studio.zone());
		if (membership == null || !membership.autoBook() || !membership.coversDate(date)) {
			return false;
		}
		if (this.reservations.lockActive(customerId, event.id()).isPresent()
				|| cancelledSince(customerId, event.id(), membership.createdAt())) {
			return false;
		}
		ProfileDetails participant = this.customers.findById(customerId).orElse(null);
		UUID bookedBy = membership.addedBy() != null ? membership.addedBy()
				: this.customers.findContactAccount(customerId).orElse(null);
		if (participant == null || bookedBy == null) {
			return false;
		}
		this.promotion.passOnExpiredOffers(event, now);
		WaitlistEntry waiting = this.waitlist.lockOpen(customerId, event.id()).orElse(null);
		Terms terms = this.rules.terms(event);
		List<EligiblePass> eligible = this.rules.passes(customerId, event, terms.date());
		if (blocker(participant, event, terms, eligible, this.reservations.activeCount(event.id()),
				othersHeldOffers(event.id(), waiting, now)) != null) {
			return false;
		}
		UUID passId = eligible.getFirst().id();
		UUID reservationId = UUID.randomUUID();
		BookingPolicies.Values policy = terms.rules();
		this.reservations.insert(reservationId, event.id(), customerId, bookedBy, SOURCE, terms.policy().policyId(),
				terms.freeCancelUntil(event), policy.cancellationAllowed(), policy.lateCancelAllowed(),
				policy.lateCancelForfeitsEntry());
		// Insert before the ledger FK, but attach funding only after its owner's lock, as booking does.
		this.entitlements.reserve(customerId, passId, event.serviceTypeId(), terms.date(), reservationId, bookedBy);
		this.reservations.attachPass(reservationId, passId);
		if (waiting != null) {
			this.waitlist.resolve(waiting.id(), WaitlistStore.BOOKED, reservationId, now);
		}
		Map<String, AuditLog.Change> changes = new LinkedHashMap<>();
		changes.put("status", new AuditLog.Change(null, "ACTIVE"));
		changes.put("customerPassId", new AuditLog.Change(null, passId));
		changes.put("trainingGroupId", new AuditLog.Change(null, membership.groupId()));
		this.auditLog.append(new AuditLog.Entry(null, MODULE, ENTITY_TYPE, reservationId, BOOKED, changes, null));
		return true;
	}

	/**
	 * Cancels the member's automatic places on the group's classes that have not started, returning
	 * the pass entries, inside the caller's transaction. Places the member booked otherwise stay.
	 *
	 * @return how many places were cancelled
	 */
	int cancelAfterLeaving(UUID groupId, UUID customerId, UUID actorId, Instant now) {
		record Row(UUID id, UUID eventId) {
		}
		List<UUID> events = eventIds(this.classes.findClasses(List.of(groupId), now, now.plus(Duration.ofDays(3660))));
		if (events.isEmpty()) {
			return 0;
		}
		List<Row> rows = this.jdbc.sql("""
				SELECT r.id, r.event_id
				FROM reservation r
				WHERE r.customer_id = :customer AND r.status = 'ACTIVE' AND r.source = :source
				  AND r.event_id IN (:events)
				ORDER BY r.event_id
				""")
			.param("customer", customerId)
			.param("source", SOURCE)
			.param("events", events)
			.query(Row.class)
			.list();
		int cancelled = 0;
		for (Row row : rows) {
			Occurrence event;
			try {
				event = this.schedule.lockIncludingPrivate(row.eventId());
			}
			catch (ApiException ex) {
				continue;
			}
			Reservation reservation = this.reservations.lockInEvent(row.eventId(), row.id()).orElse(null);
			if (reservation == null || StaffBookingService.cancellationReason(reservation, event, now) != null) {
				continue;
			}
			UUID passId = reservation.customerPassId();
			Boolean returned = passId == null ? null : Boolean.TRUE;
			this.reservations.cancel(reservation, actorId, now, returned, STUDIO_KIND);
			this.promotion.fillFreePlaces(event, customerId, now, passId == null ? List.of()
					: List.of(new WaitlistPromotion.PassStep(passId,
							() -> this.entitlements.release(customerId, passId, reservation.id(), true, actorId))));
			Map<String, AuditLog.Change> changes = new LinkedHashMap<>();
			changes.put("status", new AuditLog.Change("ACTIVE", "CANCELLED"));
			changes.put("entryReturned", new AuditLog.Change(null, returned));
			changes.put("trainingGroupId", new AuditLog.Change(groupId, null));
			this.auditLog.append(new AuditLog.Entry(actorId, MODULE, ENTITY_TYPE, reservation.id(), CANCELLED, changes,
					null));
			cancelled++;
		}
		return cancelled;
	}

	/** Where the automatic booking of one group stands: each member on each class within the horizon. */
	GroupBookingOverview overview(UUID groupId) {
		Group group = this.groups.find(groupId)
			.orElseThrow(() -> new ApiException(ErrorCode.NOT_FOUND,
					"Training group not found."));
		Instant now = this.clock.instant();
		Plan plan = plan(List.of(group), now);
		Map<UUID, Integer> booked = this.reservations.activeCounts(eventIds(plan.classes()));
		Map<UUID, ProfileDetails> profiles = this.customers
			.findAllById(plan.memberships().stream().map(Membership::customerId).distinct().toList())
			.stream()
			.collect(Collectors.toMap(ProfileDetails::id, Function.identity()));
		Map<UUID, Occurrence> occurrences = this.schedule.findAllById(eventIds(plan.classes())).stream()
			.collect(Collectors.toMap(Occurrence::id, Function.identity()));
		Map<Key, String> reasons = new HashMap<>();
		for (Cell cell : plan.missing()) {
			ProfileDetails participant = profiles.get(cell.membership().customerId());
			Occurrence event = occurrences.get(cell.groupClass().id());
			reasons.put(cell.key(), participant == null || event == null ? "PENDING" : reason(participant, event, now));
		}
		List<GroupBookingOverview.MemberRow> members = new ArrayList<>();
		for (Membership membership : plan.memberships()) {
			ProfileDetails profile = profiles.get(membership.customerId());
			if (profile == null) {
				continue;
			}
			List<GroupBookingOverview.CellView> cells = plan.cells().stream()
				.filter(cell -> cell.membership().id().equals(membership.id()))
				.map(cell -> new GroupBookingOverview.CellView(cell.groupClass().id(), cell.state(), cell.source(),
						reasons.get(cell.key())))
				.toList();
			members.add(new GroupBookingOverview.MemberRow(membership.id(), membership.customerId(),
					profile.firstName(), profile.lastName(), membership.autoBook(), membership.joinedOn(), cells));
		}
		List<GroupBookingOverview.ClassView> classViews = plan.classes().stream()
			.map(item -> new GroupBookingOverview.ClassView(item.id(), item.title(), item.startsAt(), item.status(),
					item.capacity(), booked.getOrDefault(item.id(), 0)))
			.toList();
		return new GroupBookingOverview(groupId, group.active(), group.effectiveAutoBookWeeks(),
				now.plus(Duration.ofDays(7L * group.effectiveAutoBookWeeks())), classViews, members);
	}

	/** For each active group, how many members are missing from how many classes within its horizon. */
	List<GroupBookingOverview.Summary> summaries() {
		Instant now = this.clock.instant();
		Plan plan = plan(this.groups.findActive(), now);
		Map<UUID, List<Cell>> missing = plan.missing().stream()
			.collect(Collectors.groupingBy(cell -> cell.membership().groupId()));
		return this.groups.findActive().stream()
			.map(group -> {
				List<Cell> cells = missing.getOrDefault(group.id(), List.of());
				return new GroupBookingOverview.Summary(group.id(),
						(int) cells.stream().map(cell -> cell.membership().id()).distinct().count(), cells.size());
			})
			.toList();
	}

	private String reason(ProfileDetails participant, Occurrence event, Instant now) {
		Terms terms = this.rules.terms(event);
		List<EligiblePass> eligible = this.rules.passes(participant.id(), event, terms.date());
		String blocker = blocker(participant, event, terms, eligible, this.reservations.activeCount(event.id()),
				this.waitlist.heldOffers(event.id(), now));
		return blocker != null ? blocker : "PENDING";
	}

	/**
	 * Why the participant cannot be booked on the class now, or null: an inactive profile, a full
	 * class, then the first unmet requirement in the order self-service checks them.
	 */
	private @Nullable String blocker(ProfileDetails participant, Occurrence event, Terms terms,
			List<EligiblePass> eligible, int active, int heldOffers) {
		if (!participant.active()) {
			return "CUSTOMER_NOT_ACTIVE";
		}
		if (event.capacity() != null && active + heldOffers >= event.capacity()) {
			return "CLASS_FULL";
		}
		List<String> unmet = this.rules.unmetRequirements(participant, event, terms.date(), eligible);
		return unmet.isEmpty() ? null : unmet.getFirst();
	}

	/** Places held for other waiting participants; a place offered to this one is theirs to take. */
	private int othersHeldOffers(UUID eventId, @Nullable WaitlistEntry own, Instant now) {
		int held = this.waitlist.heldOffers(eventId, now);
		boolean ownOffer = own != null && WaitlistStore.OFFERED.equals(own.status()) && own.offerExpiresAt() != null
				&& own.offerExpiresAt().isAfter(now);
		return ownOffer ? held - 1 : held;
	}

	private boolean cancelledSince(UUID customerId, UUID eventId, Instant since) {
		return this.jdbc.sql("""
				SELECT EXISTS (SELECT 1 FROM reservation WHERE customer_id = :customer AND event_id = :event
				    AND status = 'CANCELLED' AND cancelled_at >= :since)
				""")
			.param("customer", customerId)
			.param("event", eventId)
			.param("since", OffsetDateTime.ofInstant(since, ZoneOffset.UTC))
			.query(Boolean.class)
			.single();
	}

	/**
	 * Every member of the groups on every class of their group starting in {@code [now, now +
	 * horizon)}, with the state of their place.
	 */
	private Plan plan(List<Group> groups, Instant now) {
		if (groups.isEmpty()) {
			return new Plan(List.of(), List.of(), List.of());
		}
		ZoneId zone = this.studio.zone();
		Map<UUID, Group> byId = groups.stream().collect(Collectors.toMap(Group::id, Function.identity()));
		int longest = groups.stream().mapToInt(Group::effectiveAutoBookWeeks).max().orElse(0);
		List<GroupClass> classes = this.classes.findClasses(byId.keySet(), now, now.plus(Duration.ofDays(7L * longest)))
			.stream()
			.filter(item -> item.startsAt().isBefore(
					now.plus(Duration.ofDays(7L * byId.get(item.trainingGroupId()).effectiveAutoBookWeeks()))))
			.toList();
		List<Membership> memberships = this.groups.findMemberships(byId.keySet(), this.studio.today());
		Map<Key, Place> places = places(classes, memberships);
		Map<UUID, List<Membership>> membersByGroup = memberships.stream()
			.collect(Collectors.groupingBy(Membership::groupId));
		List<Cell> cells = new ArrayList<>();
		for (GroupClass groupClass : classes) {
			LocalDate date = LocalDate.ofInstant(groupClass.startsAt(), zone);
			for (Membership membership : membersByGroup.getOrDefault(groupClass.trainingGroupId(), List.of())) {
				Key key = new Key(groupClass.id(), membership.customerId());
				Place place = places.get(key);
				cells.add(new Cell(groupClass, membership, key, state(groupClass, membership, date, place),
						place != null && place.active() ? place.source() : null));
			}
		}
		return new Plan(classes, memberships, cells);
	}

	private static String state(GroupClass groupClass, Membership membership, LocalDate date, @Nullable Place place) {
		if (place != null && place.active()) {
			return "BOOKED";
		}
		if (!membership.coversDate(date)) {
			return "NOT_MEMBER";
		}
		if (!"SCHEDULED".equals(groupClass.status())) {
			return "CLASS_CANCELLED";
		}
		if (place != null && place.lastCancelledAt() != null && !place.lastCancelledAt().isBefore(membership.createdAt())) {
			return "CANCELLED";
		}
		return membership.autoBook() ? "MISSING" : "NOT_BOOKED";
	}

	/** The participants' active place on each class, or their latest cancelled one. */
	private Map<Key, Place> places(List<GroupClass> classes, List<Membership> memberships) {
		if (classes.isEmpty() || memberships.isEmpty()) {
			return Map.of();
		}
		Map<Key, Place> places = new HashMap<>();
		this.jdbc.sql("""
				SELECT event_id, customer_id, status, source, cancelled_at
				FROM reservation
				WHERE event_id IN (:events) AND customer_id IN (:customers)
				""")
			.param("events", eventIds(classes))
			.param("customers", memberships.stream().map(Membership::customerId).distinct().toList())
			.query((rs, row) -> {
				OffsetDateTime cancelledAt = rs.getObject("cancelled_at", OffsetDateTime.class);
				return Map.entry(new Key(rs.getObject("event_id", UUID.class), rs.getObject("customer_id", UUID.class)),
						new Place("ACTIVE".equals(rs.getString("status")), rs.getString("source"),
								cancelledAt == null ? null : cancelledAt.toInstant()));
			})
			.list()
			.forEach(entry -> places.merge(entry.getKey(), entry.getValue(), Place::merge));
		return places;
	}

	private static List<UUID> eventIds(Collection<GroupClass> classes) {
		return classes.stream().map(GroupClass::id).distinct().toList();
	}

	private record Key(UUID eventId, UUID customerId) {
	}

	/**
	 * @param lastCancelledAt the latest cancellation of the participant's places on the class, or null
	 */
	private record Place(boolean active, String source, @Nullable Instant lastCancelledAt) {

		Place merge(Place other) {
			if (active) {
				return this;
			}
			if (other.active) {
				return other;
			}
			Instant latest = lastCancelledAt == null ? other.lastCancelledAt
					: other.lastCancelledAt == null || lastCancelledAt.isAfter(other.lastCancelledAt) ? lastCancelledAt
							: other.lastCancelledAt;
			return new Place(false, source, latest);
		}

	}

	/**
	 * @param state {@code BOOKED}, {@code MISSING} (should be booked automatically but is not yet),
	 * {@code CANCELLED} (cancelled since joining, not booked again), {@code NOT_BOOKED} (automatic
	 * booking off), {@code NOT_MEMBER} (not a member on the class's date) or {@code CLASS_CANCELLED}
	 * @param source how an active place was booked, or null
	 */
	private record Cell(GroupClass groupClass, Membership membership, Key key, String state, @Nullable String source) {
	}

	private record Plan(List<GroupClass> classes, List<Membership> memberships, List<Cell> cells) {

		List<Cell> missing() {
			return cells.stream().filter(cell -> "MISSING".equals(cell.state())).toList();
		}

	}

}
