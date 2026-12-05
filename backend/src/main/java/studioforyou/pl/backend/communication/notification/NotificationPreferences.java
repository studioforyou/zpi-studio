package studioforyou.pl.backend.communication.notification;

import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

import org.jspecify.annotations.Nullable;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

/**
 * A person's choice of channels per role and notification type ({@code notification_preference}):
 * whether a notification is pushed to the phone screen and whether it is kept in the app's inbox.
 * Both channels are on until the person switches one off.
 */
@Repository
public class NotificationPreferences {

	/** Shown on the phone screen. */
	static final String PUSH = "PUSH";

	/** Kept in the app's inbox. */
	static final String IN_APP = "IN_APP";

	private final JdbcClient jdbc;

	NotificationPreferences(JdbcClient jdbc) {
		this.jdbc = jdbc;
	}

	/** Which channels a notification of a type uses for one account and role. */
	public record Channels(boolean push, boolean inApp) {

		static final Channels ALL = new Channels(true, true);

		/** Neither channel: the notification would reach the person nowhere. */
		public boolean none() {
			return !push && !inApp;
		}

	}

	/** One recipient of one type in one role. */
	public record Key(UUID accountId, @Nullable NotificationRole role, NotificationType type) {
	}

	/**
	 * The channels of every key. A key without a role (e.g. an older announcement recipient) uses
	 * both channels.
	 */
	public Map<Key, Channels> channels(Collection<Key> keys) {
		Map<Key, Channels> result = new HashMap<>();
		Set<UUID> accounts = keys.stream()
			.filter((key) -> key.role() != null)
			.map(Key::accountId)
			.collect(Collectors.toSet());
		Map<Key, Channels> switched = accounts.isEmpty() ? Map.of() : switchedOff(accounts);
		for (Key key : keys) {
			result.put(key, switched.getOrDefault(key, Channels.ALL));
		}
		return result;
	}

	/** The channels of one account, role and type. */
	public Channels channels(UUID accountId, @Nullable NotificationRole role, NotificationType type) {
		Key key = new Key(accountId, role, type);
		return channels(List.of(key)).get(key);
	}

	/** The account's channels in the role for each given type. */
	Map<NotificationType, Channels> of(UUID accountId, NotificationRole role, Collection<NotificationType> types) {
		Map<Key, Channels> switched = switchedOff(Set.of(accountId));
		Map<NotificationType, Channels> result = new HashMap<>();
		for (NotificationType type : types) {
			result.put(type, switched.getOrDefault(new Key(accountId, role, type), Channels.ALL));
		}
		return result;
	}

	/** Stores the account's choice for the types in the role. */
	@Transactional
	void save(UUID accountId, NotificationRole role, Map<NotificationType, Channels> choices) {
		for (Map.Entry<NotificationType, Channels> choice : choices.entrySet()) {
			save(accountId, role, choice.getKey(), PUSH, choice.getValue().push());
			save(accountId, role, choice.getKey(), IN_APP, choice.getValue().inApp());
		}
	}

	private void save(UUID accountId, NotificationRole role, NotificationType type, String channel, boolean enabled) {
		jdbc.sql("""
				INSERT INTO notification_preference (account_id, recipient_role, notification_type_id, channel, enabled)
				VALUES (:account, :role, :type, :channel, :enabled)
				ON CONFLICT (account_id, recipient_role, notification_type_id, channel) DO UPDATE
				SET enabled = EXCLUDED.enabled, updated_at = now()
				WHERE notification_preference.enabled IS DISTINCT FROM EXCLUDED.enabled
				""")
			.param("account", accountId)
			.param("role", role.name())
			.param("type", type.id())
			.param("channel", channel)
			.param("enabled", enabled)
			.update();
	}

	/** The channels of the accounts that differ from the default, by key. */
	private Map<Key, Channels> switchedOff(Collection<UUID> accountIds) {
		record Row(UUID accountId, String recipientRole, short notificationTypeId, String channel) {
		}
		List<Row> rows = jdbc.sql("""
				SELECT account_id, recipient_role, notification_type_id, channel
				FROM notification_preference
				WHERE account_id IN (:accounts) AND NOT enabled
				""")
			.param("accounts", accountIds)
			.query(Row.class)
			.list();
		Map<Key, Channels> result = new HashMap<>();
		for (Row row : rows) {
			NotificationRole role;
			try {
				role = NotificationRole.valueOf(row.recipientRole());
			}
			catch (IllegalArgumentException ex) {
				continue;
			}
			NotificationType.byId(row.notificationTypeId()).ifPresent((type) -> {
				Key key = new Key(row.accountId(), role, type);
				Channels current = result.getOrDefault(key, Channels.ALL);
				result.put(key, PUSH.equals(row.channel()) ? new Channels(false, current.inApp())
						: new Channels(current.push(), false));
			});
		}
		return result;
	}

}
