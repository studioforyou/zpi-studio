package studioforyou.pl.backend.trainings;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

import org.jspecify.annotations.Nullable;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import studioforyou.pl.backend.configuration.StudioSettings;

/**
 * Fixed training groups and their current members, for other modules.
 */
@Repository
public class TrainingGroups {

	private static final String GROUP = """
			SELECT id, name, service_type_id, is_active, auto_book_weeks
			FROM training_group
			""";

	private final JdbcClient jdbc;

	private final StudioSettings studio;

	public TrainingGroups(JdbcClient jdbc, StudioSettings studio) {
		this.jdbc = jdbc;
		this.studio = studio;
	}

	/** A group, whatever its status. */
	public Optional<Group> find(UUID groupId) {
		int studioWeeks = this.studio.groupAutoBookWeeks();
		return this.jdbc.sql(GROUP + " WHERE id = :id")
			.param("id", groupId)
			.query((rs, row) -> group(rs, studioWeeks))
			.optional();
	}

	/** Active groups, whose members are booked automatically. */
	public List<Group> findActive() {
		int studioWeeks = this.studio.groupAutoBookWeeks();
		return this.jdbc.sql(GROUP + " WHERE is_active ORDER BY name, id")
			.query((rs, row) -> group(rs, studioWeeks))
			.list();
	}

	/**
	 * Memberships of the given groups that have not ended by {@code today}: current members and
	 * people who join later.
	 */
	public List<Membership> findMemberships(Collection<UUID> groupIds, LocalDate today) {
		if (groupIds.isEmpty()) {
			return List.of();
		}
		return this.jdbc.sql("""
				SELECT id, group_id, customer_id, auto_book, joined_on, left_on, added_by, created_at
				FROM group_membership
				WHERE group_id IN (:groups) AND (left_on IS NULL OR left_on > :today)
				ORDER BY group_id, joined_on, id
				""")
			.param("groups", List.copyOf(groupIds))
			.param("today", today)
			.query((rs, row) -> new Membership(rs.getObject("id", UUID.class), rs.getObject("group_id", UUID.class),
					rs.getObject("customer_id", UUID.class), rs.getBoolean("auto_book"),
					rs.getObject("joined_on", LocalDate.class), rs.getObject("left_on", LocalDate.class),
					rs.getObject("added_by", UUID.class), rs.getObject("created_at", OffsetDateTime.class).toInstant()))
			.list();
	}

	private static Group group(ResultSet rs, int studioWeeks) throws SQLException {
		Integer own = (Integer) rs.getObject("auto_book_weeks");
		return new Group(rs.getObject("id", UUID.class), rs.getString("name"),
				rs.getObject("service_type_id", UUID.class), rs.getBoolean("is_active"), own,
				own != null ? own : studioWeeks);
	}

	/** Names of the given groups, whatever their status; unknown ids are left out. */
	public Map<UUID, String> names(Collection<UUID> groupIds) {
		if (groupIds.isEmpty()) {
			return Map.of();
		}
		record Row(UUID id, String name) {
		}
		return jdbc.sql("SELECT id, name FROM training_group WHERE id IN (:ids)")
			.param("ids", groupIds)
			.query(Row.class)
			.list()
			.stream()
			.collect(Collectors.toMap(Row::id, Row::name));
	}

	/** Groups any of the participants currently belongs to. */
	public Set<UUID> findGroupsOf(Collection<UUID> profileIds, LocalDate today) {
		if (profileIds.isEmpty()) {
			return Set.of();
		}
		return jdbc.sql("""
				SELECT DISTINCT group_id
				FROM group_membership
				WHERE customer_id IN (:ids) AND joined_on <= :today AND (left_on IS NULL OR left_on > :today)
				""")
			.param("ids", profileIds)
			.param("today", today)
			.query(UUID.class)
			.set();
	}

	/** Participants who currently belong to the group. */
	public Set<UUID> findMembers(UUID groupId, LocalDate today) {
		return jdbc.sql("""
				SELECT customer_id
				FROM group_membership
				WHERE group_id = :groupId AND joined_on <= :today AND (left_on IS NULL OR left_on > :today)
				""")
			.param("groupId", groupId)
			.param("today", today)
			.query(UUID.class)
			.set();
	}

	/**
	 * A fixed group.
	 *
	 * @param autoBookWeeks the group's own booking horizon, or {@code null} for the studio's
	 * @param effectiveAutoBookWeeks how many weeks ahead its members are booked
	 */
	public record Group(UUID id, String name, UUID serviceTypeId, boolean active, @Nullable Integer autoBookWeeks,
			int effectiveAutoBookWeeks) {
	}

	/**
	 * A participant's membership in a group: a member from {@code joinedOn} until the day before
	 * {@code leftOn}.
	 *
	 * @param autoBook whether the member is booked on the group's classes automatically
	 * @param addedBy the account that added the participant, or {@code null}
	 * @param createdAt when the membership was recorded; cancellations before it do not concern it
	 */
	public record Membership(UUID id, UUID groupId, UUID customerId, boolean autoBook, LocalDate joinedOn,
			@Nullable LocalDate leftOn, @Nullable UUID addedBy, Instant createdAt) {

		/** Whether the participant is a member on the date. */
		public boolean coversDate(LocalDate date) {
			return !joinedOn.isAfter(date) && (leftOn == null || leftOn.isAfter(date));
		}

	}

}
