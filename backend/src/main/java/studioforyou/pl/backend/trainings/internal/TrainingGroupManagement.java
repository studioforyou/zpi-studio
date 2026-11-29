package studioforyou.pl.backend.trainings.internal;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.text.Collator;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;

import org.jspecify.annotations.Nullable;

import org.springframework.context.ApplicationEventPublisher;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import studioforyou.pl.backend.audit.AuditLog;
import studioforyou.pl.backend.configuration.StudioSettings;
import studioforyou.pl.backend.customer.CustomerProfiles;
import studioforyou.pl.backend.customer.CustomerProfiles.ProfileDetails;
import studioforyou.pl.backend.offering.ServiceTypeSummary;
import studioforyou.pl.backend.offering.ServiceTypes;
import studioforyou.pl.backend.scheduling.GroupClassSeries;
import studioforyou.pl.backend.scheduling.GroupClassSeries.Series;
import studioforyou.pl.backend.shared.api.ApiException;
import studioforyou.pl.backend.shared.api.ErrorCode;
import studioforyou.pl.backend.shared.api.FieldErrorCode;
import studioforyou.pl.backend.trainings.GroupMembershipChanged;
import studioforyou.pl.backend.trainings.TrainingGroupChanged;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.AddMemberRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.CreateGroupRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.GroupSlotResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.MemberResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.SeriesResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.TrainingGroupResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.UpdateGroupRequest;

/**
 * Administrators manage fixed groups (#109): the group with its kind of classes and booking
 * horizon, its members with their history, and the recurring series whose occurrences are the
 * group's classes. Booking reacts to the published changes: it books members on the group's
 * classes and cancels the automatic bookings of someone who left.
 * <p>
 * A group is never deleted, since classes, chats and announcements refer to it; deactivating it
 * stops the automatic booking. A membership is never deleted either: leaving sets its last day.
 * Changes of one group are serialized by the group's row lock.
 */
@Service
@Transactional
class TrainingGroupManagement {

	private static final String MODULE = "trainings";

	private static final String GROUP = "training_group";

	private static final String MEMBERSHIP = "group_membership";

	/** How far ahead a membership may start. */
	private static final int MAX_JOIN_AHEAD_DAYS = 366;

	private static final Comparator<MemberResponse> BY_NAME;

	static {
		Collator collator = Collator.getInstance(Locale.forLanguageTag("pl"));
		BY_NAME = Comparator.comparing(MemberResponse::lastName, collator)
			.thenComparing(MemberResponse::firstName, collator)
			.thenComparing(MemberResponse::joinedOn)
			.thenComparing(MemberResponse::membershipId);
	}

	private final JdbcClient jdbc;

	private final StudioSettings studio;

	private final ServiceTypes services;

	private final CustomerProfiles customers;

	private final GroupClassSeries series;

	private final AuditLog auditLog;

	private final ApplicationEventPublisher events;

	private final Clock clock = Clock.systemUTC();

	TrainingGroupManagement(JdbcClient jdbc, StudioSettings studio, ServiceTypes services, CustomerProfiles customers,
			GroupClassSeries series, AuditLog auditLog, ApplicationEventPublisher events) {
		this.jdbc = jdbc;
		this.studio = studio;
		this.services = services;
		this.customers = customers;
		this.series = series;
		this.auditLog = auditLog;
		this.events = events;
	}

	@Transactional(readOnly = true)
	List<TrainingGroupResponse> list(@Nullable Boolean active) {
		String where = (active == null) ? "" : "WHERE is_active = :active";
		var query = this.jdbc.sql(GroupRow.SELECT + where + " ORDER BY name, id");
		if (active != null) {
			query = query.param("active", active);
		}
		return responses(query.query(GroupRow::map).list());
	}

	@Transactional(readOnly = true)
	TrainingGroupResponse get(UUID groupId) {
		return responses(List.of(find(groupId, ""))).getFirst();
	}

	TrainingGroupResponse create(UUID actorId, CreateGroupRequest request) {
		String name = request.name().strip();
		requireGroupService(request.serviceTypeId());
		requireUniqueName(name, null);
		UUID id = this.jdbc.sql("""
				INSERT INTO training_group (name, service_type_id, auto_book_weeks) VALUES (:name, :service, :weeks)
				RETURNING id
				""")
			.param("name", name)
			.param("service", request.serviceTypeId())
			.param("weeks", request.autoBookWeeks())
			.query(UUID.class)
			.single();
		Map<String, AuditLog.Change> changes = new LinkedHashMap<>();
		changes.put("name", new AuditLog.Change(null, name));
		changes.put("serviceTypeId", new AuditLog.Change(null, request.serviceTypeId()));
		changes.put("autoBookWeeks", new AuditLog.Change(null, request.autoBookWeeks()));
		audit(actorId, GROUP, id, "TRAINING_GROUP_CREATED", changes);
		return get(id);
	}

	TrainingGroupResponse update(UUID actorId, UUID groupId, UpdateGroupRequest request) {
		GroupRow group = find(groupId, " FOR UPDATE");
		String name = request.name().strip();
		if (group.active() && !name.equalsIgnoreCase(group.name())) {
			requireUniqueName(name, groupId);
		}
		Map<String, AuditLog.Change> changes = new LinkedHashMap<>();
		if (!name.equals(group.name())) {
			changes.put("name", new AuditLog.Change(group.name(), name));
		}
		if (!Objects.equals(request.autoBookWeeks(), group.autoBookWeeks())) {
			changes.put("autoBookWeeks", new AuditLog.Change(group.autoBookWeeks(), request.autoBookWeeks()));
		}
		if (changes.isEmpty()) {
			return get(groupId);
		}
		this.jdbc.sql("UPDATE training_group SET name = :name, auto_book_weeks = :weeks, updated_at = now() WHERE id = :id")
			.param("name", name)
			.param("weeks", request.autoBookWeeks())
			.param("id", groupId)
			.update();
		audit(actorId, GROUP, groupId, "TRAINING_GROUP_CHANGED", changes);
		if (changes.containsKey("autoBookWeeks") && group.active()) {
			this.events.publishEvent(new TrainingGroupChanged(groupId, actorId));
		}
		return get(groupId);
	}

	/**
	 * Deactivating a group stops the automatic booking of its members; their reservations, the
	 * memberships and the linked series stay. Repeating it changes nothing.
	 */
	TrainingGroupResponse changeStatus(UUID actorId, UUID groupId, boolean active) {
		GroupRow group = find(groupId, " FOR UPDATE");
		if (group.active() == active) {
			return get(groupId);
		}
		if (active) {
			requireUniqueName(group.name(), groupId);
		}
		this.jdbc.sql("UPDATE training_group SET is_active = :active, updated_at = now() WHERE id = :id")
			.param("active", active)
			.param("id", groupId)
			.update();
		audit(actorId, GROUP, groupId, active ? "TRAINING_GROUP_REACTIVATED" : "TRAINING_GROUP_DEACTIVATED",
				Map.of("isActive", new AuditLog.Change(!active, active)));
		if (active) {
			this.events.publishEvent(new TrainingGroupChanged(groupId, actorId));
		}
		return get(groupId);
	}

	/** Current and future members, also former ones with {@code includeFormer}, by name. */
	@Transactional(readOnly = true)
	List<MemberResponse> members(UUID groupId, boolean includeFormer) {
		find(groupId, "");
		LocalDate today = this.studio.today();
		String former = includeFormer ? "" : " AND (left_on IS NULL OR left_on > :today)";
		List<MembershipRow> rows = this.jdbc.sql(MembershipRow.SELECT + " WHERE group_id = :group" + former)
			.param("group", groupId)
			.param("today", today)
			.query(MembershipRow::map)
			.list();
		return memberResponses(rows).stream().sorted(BY_NAME).toList();
	}

	MemberResponse addMember(UUID actorId, UUID groupId, AddMemberRequest request) {
		GroupRow group = find(groupId, " FOR UPDATE");
		requireActive(group);
		ProfileDetails participant = this.customers.findById(request.customerId())
			.orElseThrow(() -> new ApiException(ErrorCode.NOT_FOUND, "Participant not found."));
		if (!participant.active()) {
			throw new ApiException(ErrorCode.CUSTOMER_NOT_ACTIVE, "The participant's profile is not active.");
		}
		LocalDate today = this.studio.today();
		LocalDate joinedOn = request.joinedOn() != null ? request.joinedOn() : today;
		if (joinedOn.isAfter(today.plusDays(MAX_JOIN_AHEAD_DAYS))) {
			throw ApiException.invalidField("joinedOn", FieldErrorCode.OUT_OF_RANGE,
					"The membership can start at most a year ahead.");
		}
		boolean member = this.jdbc.sql("""
				SELECT EXISTS (SELECT 1 FROM group_membership WHERE group_id = :group AND customer_id = :customer
				    AND (left_on IS NULL OR left_on > :today))
				""")
			.param("group", groupId)
			.param("customer", participant.id())
			.param("today", today)
			.query(Boolean.class)
			.single();
		if (member) {
			throw new ApiException(ErrorCode.ALREADY_GROUP_MEMBER, "The participant already belongs to the group.");
		}
		boolean autoBook = request.autoBook() == null || request.autoBook();
		MembershipRow row = this.jdbc.sql("""
				INSERT INTO group_membership (group_id, customer_id, auto_book, joined_on, added_by)
				VALUES (:group, :customer, :autoBook, :joinedOn, :actor)
				RETURNING id, group_id, customer_id, auto_book, joined_on, left_on
				""")
			.param("group", groupId)
			.param("customer", participant.id())
			.param("autoBook", autoBook)
			.param("joinedOn", joinedOn)
			.param("actor", actorId)
			.query(MembershipRow::map)
			.single();
		Map<String, AuditLog.Change> changes = new LinkedHashMap<>();
		changes.put("groupId", new AuditLog.Change(null, groupId));
		changes.put("customerId", new AuditLog.Change(null, participant.id()));
		changes.put("joinedOn", new AuditLog.Change(null, joinedOn.toString()));
		changes.put("autoBook", new AuditLog.Change(null, autoBook));
		audit(actorId, MEMBERSHIP, row.id(), "GROUP_MEMBER_ADDED", changes);
		this.events.publishEvent(new GroupMembershipChanged(groupId, row.id(), participant.id(),
				GroupMembershipChanged.Change.JOINED, actorId));
		return memberResponses(List.of(row)).getFirst();
	}

	MemberResponse changeMember(UUID actorId, UUID groupId, UUID membershipId, boolean autoBook) {
		find(groupId, " FOR UPDATE");
		MembershipRow row = currentMembership(groupId, membershipId);
		if (row.autoBook() != autoBook) {
			row = this.jdbc.sql("UPDATE group_membership SET auto_book = :autoBook WHERE id = :id "
					+ "RETURNING id, group_id, customer_id, auto_book, joined_on, left_on")
				.param("autoBook", autoBook)
				.param("id", membershipId)
				.query(MembershipRow::map)
				.single();
			audit(actorId, MEMBERSHIP, membershipId, "GROUP_MEMBER_AUTO_BOOK_CHANGED",
					Map.of("autoBook", new AuditLog.Change(!autoBook, autoBook)));
			this.events.publishEvent(new GroupMembershipChanged(groupId, membershipId, row.customerId(),
					autoBook ? GroupMembershipChanged.Change.AUTO_BOOK_ON : GroupMembershipChanged.Change.AUTO_BOOK_OFF,
					actorId));
		}
		return memberResponses(List.of(row)).getFirst();
	}

	/**
	 * Ends the membership today; a membership that would only start later ends before it starts.
	 * Booking cancels the member's automatic bookings of the group's classes that have not started,
	 * in this transaction.
	 */
	MemberResponse removeMember(UUID actorId, UUID groupId, UUID membershipId) {
		find(groupId, " FOR UPDATE");
		MembershipRow row = currentMembership(groupId, membershipId);
		LocalDate today = this.studio.today();
		LocalDate leftOn = row.joinedOn().isAfter(today) ? row.joinedOn() : today;
		row = this.jdbc.sql("UPDATE group_membership SET left_on = :leftOn WHERE id = :id "
				+ "RETURNING id, group_id, customer_id, auto_book, joined_on, left_on")
			.param("leftOn", leftOn)
			.param("id", membershipId)
			.query(MembershipRow::map)
			.single();
		audit(actorId, MEMBERSHIP, membershipId, "GROUP_MEMBER_REMOVED",
				Map.of("leftOn", new AuditLog.Change(null, leftOn.toString())));
		this.events.publishEvent(new GroupMembershipChanged(groupId, membershipId, row.customerId(),
				GroupMembershipChanged.Change.LEFT, actorId));
		return memberResponses(List.of(row)).getFirst();
	}

	@Transactional(readOnly = true)
	List<SeriesResponse> series(UUID groupId) {
		GroupRow group = find(groupId, "");
		return seriesResponses(this.series.findOfGroups(List.of(groupId)).getOrDefault(groupId, List.of()),
				Map.of(groupId, group.name()));
	}

	/** Running series of the group's kind of classes, also those of other groups, which cannot be linked. */
	@Transactional(readOnly = true)
	List<SeriesResponse> seriesCandidates(UUID groupId) {
		GroupRow group = find(groupId, "");
		List<Series> running = this.series.findRunning(group.serviceTypeId(), this.studio.today());
		List<UUID> groupIds = running.stream().map(Series::trainingGroupId).filter(Objects::nonNull).distinct().toList();
		return seriesResponses(running, names(groupIds));
	}

	SeriesResponse linkSeries(UUID actorId, UUID groupId, UUID seriesId) {
		GroupRow group = find(groupId, " FOR UPDATE");
		requireActive(group);
		Series linked = this.series.link(seriesId, groupId, group.serviceTypeId(), actorId, this.clock.instant(),
				this.studio.today());
		this.events.publishEvent(new TrainingGroupChanged(groupId, actorId));
		return seriesResponses(List.of(linked), Map.of(groupId, group.name())).getFirst();
	}

	void unlinkSeries(UUID actorId, UUID groupId, UUID seriesId) {
		find(groupId, " FOR UPDATE");
		this.series.unlink(seriesId, groupId, actorId, this.clock.instant());
	}

	@Transactional(readOnly = true)
	int defaultAutoBookWeeks() {
		return this.studio.groupAutoBookWeeks();
	}

	int changeDefaultAutoBookWeeks(UUID actorId, int weeks) {
		int before = this.studio.groupAutoBookWeeks();
		if (before == weeks) {
			return weeks;
		}
		this.studio.changeGroupAutoBookWeeks(weeks).ifPresent((studioId) -> this.auditLog.append(new AuditLog.Entry(
				actorId, "configuration", "studio", studioId, "GROUP_AUTO_BOOK_WEEKS_CHANGED",
				Map.of("groupAutoBookWeeks", new AuditLog.Change(before, weeks)), null)));
		this.events.publishEvent(new TrainingGroupChanged(null, actorId));
		return this.studio.groupAutoBookWeeks();
	}

	private List<TrainingGroupResponse> responses(List<GroupRow> groups) {
		if (groups.isEmpty()) {
			return List.of();
		}
		int studioWeeks = this.studio.groupAutoBookWeeks();
		List<UUID> ids = groups.stream().map(GroupRow::id).toList();
		Map<UUID, Integer> counts = this.jdbc.sql("""
				SELECT group_id, count(*) AS members FROM group_membership
				WHERE group_id IN (:ids) AND joined_on <= :today AND (left_on IS NULL OR left_on > :today)
				GROUP BY group_id
				""")
			.param("ids", ids)
			.param("today", this.studio.today())
			.query((rs, row) -> Map.entry(rs.getObject("group_id", UUID.class), rs.getInt("members")))
			.list()
			.stream()
			.collect(Collectors.toMap(Map.Entry::getKey, Map.Entry::getValue));
		Map<UUID, List<Series>> series = this.series.findOfGroups(ids);
		return groups.stream()
			.map(group -> new TrainingGroupResponse(group.id(), group.name(), group.serviceTypeId(), group.active(),
					group.autoBookWeeks(), group.autoBookWeeks() != null ? group.autoBookWeeks() : studioWeeks,
					counts.getOrDefault(group.id(), 0), series.getOrDefault(group.id(), List.of()).stream()
						.filter(item -> "ACTIVE".equals(item.status()))
						.map(item -> new GroupSlotResponse(item.id(), item.weekday(), item.localStartTime(),
								item.durationMinutes()))
						.toList(),
					group.createdAt()))
			.toList();
	}

	private List<MemberResponse> memberResponses(List<MembershipRow> rows) {
		Map<UUID, ProfileDetails> profiles = this.customers
			.findAllById(rows.stream().map(MembershipRow::customerId).distinct().toList())
			.stream()
			.collect(Collectors.toMap(ProfileDetails::id, Function.identity()));
		return rows.stream()
			.filter(row -> profiles.containsKey(row.customerId()))
			.map(row -> {
				ProfileDetails profile = profiles.get(row.customerId());
				return new MemberResponse(row.id(), row.customerId(), profile.firstName(), profile.lastName(),
						profile.kind(), profile.active(), row.autoBook(), row.joinedOn(), row.leftOn());
			})
			.toList();
	}

	private static List<SeriesResponse> seriesResponses(List<Series> series, Map<UUID, String> groupNames) {
		return series.stream()
			.map(item -> new SeriesResponse(item.id(), item.title(), item.weekday(), item.localStartTime(),
					item.durationMinutes(), item.intervalWeeks(), item.startsOn(), item.endsOn(), item.status(),
					item.capacity(), item.roomName(), item.staffName(), item.trainingGroupId(),
					item.trainingGroupId() == null ? null : groupNames.get(item.trainingGroupId())))
			.toList();
	}

	private Map<UUID, String> names(List<UUID> groupIds) {
		if (groupIds.isEmpty()) {
			return Map.of();
		}
		return this.jdbc.sql("SELECT id, name FROM training_group WHERE id IN (:ids)")
			.param("ids", groupIds)
			.query((rs, row) -> Map.entry(rs.getObject("id", UUID.class), rs.getString("name")))
			.list()
			.stream()
			.collect(Collectors.toMap(Map.Entry::getKey, Map.Entry::getValue));
	}

	private GroupRow find(UUID groupId, String lock) {
		return this.jdbc.sql(GroupRow.SELECT + " WHERE id = :id" + lock)
			.param("id", groupId)
			.query(GroupRow::map)
			.optional()
			.orElseThrow(() -> new ApiException(ErrorCode.NOT_FOUND, "Training group not found."));
	}

	private MembershipRow currentMembership(UUID groupId, UUID membershipId) {
		return this.jdbc.sql(MembershipRow.SELECT + """
				 WHERE id = :id AND group_id = :group AND (left_on IS NULL OR left_on > :today) FOR UPDATE
				""")
			.param("id", membershipId)
			.param("group", groupId)
			.param("today", this.studio.today())
			.query(MembershipRow::map)
			.optional()
			.orElseThrow(() -> new ApiException(ErrorCode.NOT_FOUND, "No current membership with this id in the group."));
	}

	private static void requireActive(GroupRow group) {
		if (!group.active()) {
			throw new ApiException(ErrorCode.TRAINING_GROUP_INACTIVE, "The group is inactive.");
		}
	}

	private void requireGroupService(UUID serviceTypeId) {
		ServiceTypeSummary service = this.services.findById(serviceTypeId).orElse(null);
		if (service == null || !service.active() || "PERSONAL_TRAINING".equals(service.category())) {
			throw ApiException.invalidField("serviceTypeId", FieldErrorCode.INVALID_VALUE,
					"Choose an active kind of classes that is not personal training.");
		}
	}

	private void requireUniqueName(String name, @Nullable UUID except) {
		boolean used = this.jdbc.sql("""
				SELECT EXISTS (SELECT 1 FROM training_group
				    WHERE is_active AND lower(name) = lower(:name) AND id IS DISTINCT FROM :except)
				""")
			.param("name", name)
			.param("except", except)
			.query(Boolean.class)
			.single();
		if (used) {
			throw new ApiException(ErrorCode.TRAINING_GROUP_NAME_ALREADY_USED, "An active group with this name exists.");
		}
	}

	private void audit(UUID actorId, String entityType, UUID entityId, String action, Map<String, AuditLog.Change> changes) {
		this.auditLog.append(new AuditLog.Entry(actorId, MODULE, entityType, entityId, action, changes, null));
	}

	private record GroupRow(UUID id, String name, UUID serviceTypeId, boolean active, @Nullable Integer autoBookWeeks,
			Instant createdAt) {

		static final String SELECT = """
				SELECT id, name, service_type_id, is_active, auto_book_weeks, created_at
				FROM training_group
				""";

		static GroupRow map(ResultSet rs, int rowNum) throws SQLException {
			return new GroupRow(rs.getObject("id", UUID.class), rs.getString("name"),
					rs.getObject("service_type_id", UUID.class), rs.getBoolean("is_active"),
					(Integer) rs.getObject("auto_book_weeks"),
					rs.getObject("created_at", OffsetDateTime.class).withOffsetSameInstant(ZoneOffset.UTC).toInstant());
		}

	}

	private record MembershipRow(UUID id, UUID groupId, UUID customerId, boolean autoBook, LocalDate joinedOn,
			@Nullable LocalDate leftOn) {

		static final String SELECT = """
				SELECT id, group_id, customer_id, auto_book, joined_on, left_on
				FROM group_membership
				""";

		static MembershipRow map(ResultSet rs, int rowNum) throws SQLException {
			return new MembershipRow(rs.getObject("id", UUID.class), rs.getObject("group_id", UUID.class),
					rs.getObject("customer_id", UUID.class), rs.getBoolean("auto_book"),
					rs.getObject("joined_on", LocalDate.class), rs.getObject("left_on", LocalDate.class));
		}

	}

}
