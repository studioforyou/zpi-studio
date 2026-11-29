package studioforyou.pl.backend.communication.notification;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

import org.springframework.stereotype.Service;

import studioforyou.pl.backend.communication.notification.NotificationPreferences.Channels;
import studioforyou.pl.backend.communication.notification.NotificationPreferences.Key;
import studioforyou.pl.backend.communication.notification.NotificationStore.TypeSettings;
import studioforyou.pl.backend.identity.AccountRoles;

/**
 * The one way to notify someone: every notification, whether from the reminder job or from a
 * listener of a business event, goes through {@link #notifyNow}. It applies the administrator's
 * settings (a switched-off type creates nothing), fills the type's template, marks who and which
 * role the notification is about, stores it once per deduplication key and sends it straight away.
 * The recipient's own preferences decide whether it is kept in the inbox and whether it is pushed;
 * with both switched off nothing is created.
 */
@Service
public class Notifications {

	/** Roles that use the mobile app; an account with more than one of them sees which one a notification concerns. */
	private static final Set<String> APP_ROLES = Set.of(NotificationRole.CLIENT.name(), NotificationRole.TRAINER.name());

	private static final int TITLE_MAX = 200;

	private final NotificationStore store;

	private final NotificationDispatcher dispatcher;

	private final AccountRoles accountRoles;

	private final NotificationPreferences preferences;

	Notifications(NotificationStore store, NotificationDispatcher dispatcher, AccountRoles accountRoles,
			NotificationPreferences preferences) {
		this.store = store;
		this.dispatcher = dispatcher;
		this.accountRoles = accountRoles;
		this.preferences = preferences;
	}

	/**
	 * Creates the notifications that do not exist yet and sends them. Call it after the business
	 * change is committed, never inside its transaction: a push failure must not undo it.
	 *
	 * @return how many new notifications were created
	 */
	public int notifyNow(List<NotificationRequest> requests) {
		List<UUID> created = create(requests);
		dispatcher.dispatch(created);
		return created.size();
	}

	/**
	 * Like {@link #notifyNow}, but a notification that already exists under the same deduplication
	 * key is brought up to date instead of skipped: it gets the new title, text and data, moves to
	 * {@code scheduledFor}, becomes unread and is sent again. Nothing happens when the request holds
	 * the same data or is older than the notification (e.g. a re-delivered event), so a group of
	 * changes, e.g. the unread messages of a conversation, keeps one notification.
	 *
	 * @return how many notifications were created or updated
	 */
	public int notifyNowOrUpdate(List<NotificationRequest> requests) {
		List<UUID> changed = create(requests, true);
		dispatcher.dispatch(changed);
		return changed.size();
	}

	/**
	 * Marks the account's unread notifications of a type read when their data has the value, e.g.
	 * the new message notifications of a conversation once the account has read it.
	 *
	 * @return how many were unread until now
	 */
	public int markRead(UUID accountId, NotificationType type, String dataKey, String dataValue) {
		return store.markReadByData(accountId, type, dataKey, dataValue);
	}

	/** Stores the notifications without sending them; returns the IDs of the new ones. */
	List<UUID> create(List<NotificationRequest> requests) {
		return create(requests, false);
	}

	private List<UUID> create(List<NotificationRequest> requests, boolean update) {
		if (requests.isEmpty()) {
			return List.of();
		}
		Map<NotificationType, TypeSettings> settings = requests.stream()
			.map(NotificationRequest::type)
			.distinct()
			.collect(Collectors.toMap((type) -> type, store::settings));
		Map<UUID, Set<String>> roles = accountRoles
			.rolesOf(requests.stream().map(NotificationRequest::recipientId).collect(Collectors.toSet()));
		Map<Key, Channels> channels = preferences.channels(requests.stream().map(Notifications::key).toList());
		List<UUID> created = new ArrayList<>();
		for (NotificationRequest request : requests) {
			TypeSettings typeSettings = settings.get(request.type());
			Channels recipientChannels = channels.get(key(request));
			if (!typeSettings.enabled() || recipientChannels.none()) {
				continue;
			}
			boolean severalRoles = roles.getOrDefault(request.recipientId(), Set.of()).stream()
				.filter(APP_ROLES::contains)
				.count() > 1;
			String title = title(typeSettings.subject(), request, severalRoles);
			String body = NotificationTemplates.render(typeSettings.body(), request.values()).strip();
			boolean inApp = recipientChannels.inApp();
			(update ? store.upsert(request, title, body, inApp) : store.insert(request, title, body, inApp))
				.ifPresent(created::add);
		}
		return created;
	}

	private static Key key(NotificationRequest request) {
		return new Key(request.recipientId(), request.role(), request.type());
	}

	/**
	 * The rendered title with what it concerns in front: the role for an account with several
	 * roles, the participant's first name for a guardian of a child (also about the guardian),
	 * e.g. "Klient · Kuba: Przypomnienie o zajęciach".
	 */
	static String title(String subjectTemplate, NotificationRequest request, boolean severalRoles) {
		String title = NotificationTemplates.render(subjectTemplate, request.values()).strip();
		List<String> context = new ArrayList<>();
		if (severalRoles) {
			context.add(request.role().label());
		}
		if (request.subjectName() != null && !request.subjectName().isBlank()) {
			context.add(request.subjectName().strip());
		}
		if (!context.isEmpty()) {
			title = String.join(" · ", context) + ": " + title;
		}
		return title.length() <= TITLE_MAX ? title : title.substring(0, TITLE_MAX - 1) + "…";
	}

}
