package studioforyou.pl.backend.scheduling;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Collection;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import java.util.stream.Collectors;

import org.jspecify.annotations.Nullable;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import studioforyou.pl.backend.audit.AuditLog;
import studioforyou.pl.backend.shared.api.ApiException;
import studioforyou.pl.backend.shared.api.ErrorCode;
import studioforyou.pl.backend.staff.StaffProfiles;

/**
 * The recurring series whose occurrences are the classes of a fixed group, and those classes. A
 * series belongs to at most one group; linking it makes its occurrences that have not started yet
 * classes of the group, and unlinking it takes them out of the group again. Occurrences that have
 * already started keep their group, so past attendance stays with it.
 */
@Repository
public class GroupClassSeries {

	private static final String MODULE = "scheduling";

	private static final String ENTITY_TYPE = "recurrence_series";

	static final String GROUP_CHANGED = "SERIES_GROUP_CHANGED";

	private static final String SELECT = """
			SELECT s.id, s.service_type_id, s.training_group_id, s.title, s.weekday, s.local_start_time,
			       s.duration_minutes, s.interval_weeks, s.starts_on, s.ends_on, s.status, s.capacity,
			       s.default_resource_id, r.name AS room_name, s.default_staff_id
			FROM recurrence_series s
			LEFT JOIN resource r ON r.id = s.default_resource_id
			""";

	private static final Comparator<Series> BY_TIME = Comparator.comparingInt(Series::weekday)
		.thenComparing(Series::localStartTime)
		.thenComparing(Series::id);

	private final JdbcClient jdbc;

	private final StaffProfiles staff;

	private final AuditLog auditLog;

	public GroupClassSeries(JdbcClient jdbc, StaffProfiles staff, AuditLog auditLog) {
		this.jdbc = jdbc;
		this.staff = staff;
		this.auditLog = auditLog;
	}

	/** The series linked to each of the given groups, by weekday and time; groups without any are left out. */
	@Transactional(readOnly = true)
	public Map<UUID, List<Series>> findOfGroups(Collection<UUID> groupIds) {
		if (groupIds.isEmpty()) {
			return Map.of();
		}
		List<Series> series = withStaff(this.jdbc.sql(SELECT + " WHERE s.training_group_id IN (:groups)")
			.param("groups", List.copyOf(groupIds))
			.query(GroupClassSeries::row)
			.list());
		return series.stream()
			.sorted(BY_TIME)
			.collect(Collectors.groupingBy(Series::trainingGroupId, LinkedHashMap::new, Collectors.toList()));
	}

	/**
	 * Series of the service that are still running on {@code today}, linked to a group or not, by
	 * weekday and time: the ones a group of that service can take.
	 */
	@Transactional(readOnly = true)
	public List<Series> findRunning(UUID serviceTypeId, LocalDate today) {
		return withStaff(this.jdbc.sql(SELECT + """
				 WHERE s.service_type_id = :service AND s.status = 'ACTIVE' AND (s.ends_on IS NULL OR s.ends_on >= :today)
				""")
			.param("service", serviceTypeId)
			.param("today", today)
			.query(GroupClassSeries::row)
			.list()).stream().sorted(BY_TIME).toList();
	}

	/**
	 * Links the series to the group. Its occurrences that start after {@code now} become classes
	 * of the group. Linking it to its own group again changes nothing.
	 *
	 * @param serviceTypeId the group's service; the series must have the same
	 * @throws ApiException {@code NOT_FOUND} for an unknown series, {@code SERIES_SERVICE_MISMATCH},
	 * {@code SERIES_ENDED} for a series that no longer runs, {@code SERIES_IN_OTHER_GROUP}
	 */
	@Transactional(propagation = Propagation.MANDATORY)
	public Series link(UUID seriesId, UUID groupId, UUID serviceTypeId, UUID actorId, Instant now, LocalDate today) {
		Series series = lock(seriesId);
		if (groupId.equals(series.trainingGroupId())) {
			return series;
		}
		if (!series.serviceTypeId().equals(serviceTypeId)) {
			throw new ApiException(ErrorCode.SERIES_SERVICE_MISMATCH,
					"The series is of another kind of classes than the group.");
		}
		if (!"ACTIVE".equals(series.status()) || (series.endsOn() != null && series.endsOn().isBefore(today))) {
			throw new ApiException(ErrorCode.SERIES_ENDED, "The series has ended.");
		}
		if (series.trainingGroupId() != null) {
			throw new ApiException(ErrorCode.SERIES_IN_OTHER_GROUP, "The series belongs to another group.");
		}
		return change(series, groupId, actorId, now);
	}

	/**
	 * Takes the series out of the group: its occurrences that start after {@code now} are no longer
	 * classes of the group. Reservations on them stay.
	 *
	 * @throws ApiException {@code NOT_FOUND} when the series is not linked to the group
	 */
	@Transactional(propagation = Propagation.MANDATORY)
	public void unlink(UUID seriesId, UUID groupId, UUID actorId, Instant now) {
		Series series = lock(seriesId);
		if (!groupId.equals(series.trainingGroupId())) {
			throw new ApiException(ErrorCode.NOT_FOUND, "The series is not linked to this group.");
		}
		change(series, null, actorId, now);
	}

	/**
	 * Classes of the given groups starting in {@code [from, to)}, cancelled ones included, earliest
	 * first.
	 */
	@Transactional(readOnly = true)
	public List<GroupClass> findClasses(Collection<UUID> groupIds, Instant from, Instant to) {
		if (groupIds.isEmpty() || !from.isBefore(to)) {
			return List.of();
		}
		return this.jdbc.sql("""
				SELECT id, training_group_id, title, starts_at, ends_at, status, capacity
				FROM schedule_event
				WHERE training_group_id IN (:groups) AND starts_at >= :from AND starts_at < :to
				ORDER BY starts_at, id
				""")
			.param("groups", List.copyOf(groupIds))
			.param("from", utc(from))
			.param("to", utc(to))
			.query((rs, row) -> new GroupClass(rs.getObject("id", UUID.class),
					rs.getObject("training_group_id", UUID.class), rs.getString("title"), instant(rs, "starts_at"),
					instant(rs, "ends_at"), rs.getString("status"), (Integer) rs.getObject("capacity")))
			.list();
	}

	private Series lock(UUID seriesId) {
		return withStaff(this.jdbc.sql(SELECT + " WHERE s.id = :id FOR UPDATE OF s")
			.param("id", seriesId)
			.query(GroupClassSeries::row)
			.optional()
			.map(List::of)
			.orElseThrow(() -> new ApiException(ErrorCode.NOT_FOUND, "Series not found."))).getFirst();
	}

	private Series change(Series series, @Nullable UUID groupId, UUID actorId, Instant now) {
		this.jdbc.sql("UPDATE recurrence_series SET training_group_id = :group, updated_at = :now WHERE id = :id")
			.param("group", groupId)
			.param("now", utc(now))
			.param("id", series.id())
			.update();
		// A changed group changes which booking rules apply, so concurrent edits must reload the event.
		this.jdbc.sql("""
				UPDATE schedule_event SET training_group_id = :group, updated_at = :now, version = version + 1
				WHERE series_id = :id AND starts_at > :now AND training_group_id IS DISTINCT FROM :group
				""")
			.param("group", groupId)
			.param("now", utc(now))
			.param("id", series.id())
			.update();
		Map<String, AuditLog.Change> changes = new LinkedHashMap<>();
		changes.put("trainingGroupId", new AuditLog.Change(series.trainingGroupId(), groupId));
		this.auditLog.append(new AuditLog.Entry(actorId, MODULE, ENTITY_TYPE, series.id(), GROUP_CHANGED, changes, null));
		return series.withGroup(groupId);
	}

	private List<Series> withStaff(List<Series> series) {
		List<UUID> staffIds = series.stream().map(Series::staffId).filter(Objects::nonNull).distinct().toList();
		if (staffIds.isEmpty()) {
			return series;
		}
		Map<UUID, String> names = this.staff.findAllById(staffIds).stream()
			.collect(Collectors.toMap(StaffProfiles.StaffMember::id, StaffProfiles.StaffMember::displayName));
		return series.stream()
			.map(item -> item.staffId() == null ? item : item.withStaffName(names.get(item.staffId())))
			.toList();
	}

	private static Series row(ResultSet rs, int rowNum) throws SQLException {
		return new Series(rs.getObject("id", UUID.class), rs.getObject("service_type_id", UUID.class),
				rs.getObject("training_group_id", UUID.class), rs.getString("title"), rs.getShort("weekday"),
				rs.getObject("local_start_time", LocalTime.class), rs.getShort("duration_minutes"),
				rs.getShort("interval_weeks"), rs.getObject("starts_on", LocalDate.class),
				rs.getObject("ends_on", LocalDate.class), rs.getString("status"), (Integer) rs.getObject("capacity"),
				rs.getObject("default_resource_id", UUID.class), rs.getString("room_name"),
				rs.getObject("default_staff_id", UUID.class), null);
	}

	private static Instant instant(ResultSet rs, String column) throws SQLException {
		return rs.getObject(column, OffsetDateTime.class).toInstant();
	}

	private static OffsetDateTime utc(Instant instant) {
		return OffsetDateTime.ofInstant(instant, ZoneOffset.UTC);
	}

	/**
	 * A recurring series in the studio's local time.
	 *
	 * @param weekday ISO weekday, 1 = Monday
	 * @param status {@code ACTIVE} or {@code ENDED}
	 * @param endsOn the last day of the series, or {@code null} for a series without an end
	 * @param roomId the series' main room, or {@code null}
	 * @param staffId the series' lead staff member, or {@code null}
	 */
	public record Series(UUID id, UUID serviceTypeId, @Nullable UUID trainingGroupId, @Nullable String title,
			int weekday, LocalTime localStartTime, int durationMinutes, int intervalWeeks, LocalDate startsOn,
			@Nullable LocalDate endsOn, String status, @Nullable Integer capacity, @Nullable UUID roomId,
			@Nullable String roomName, @Nullable UUID staffId, @Nullable String staffName) {

		Series withGroup(@Nullable UUID groupId) {
			return new Series(id, serviceTypeId, groupId, title, weekday, localStartTime, durationMinutes,
					intervalWeeks, startsOn, endsOn, status, capacity, roomId, roomName, staffId, staffName);
		}

		Series withStaffName(@Nullable String name) {
			return new Series(id, serviceTypeId, trainingGroupId, title, weekday, localStartTime, durationMinutes,
					intervalWeeks, startsOn, endsOn, status, capacity, roomId, roomName, staffId, name);
		}

	}

	/**
	 * A dated class of a fixed group.
	 *
	 * @param status {@code SCHEDULED}, {@code COMPLETED} or {@code CANCELLED}
	 * @param capacity places of the class, or {@code null} without a limit
	 */
	public record GroupClass(UUID id, UUID trainingGroupId, @Nullable String title, Instant startsAt, Instant endsAt,
			String status, @Nullable Integer capacity) {
	}

}
