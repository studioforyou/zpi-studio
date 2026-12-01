package studioforyou.pl.backend.communication.notification;

import java.util.List;
import java.util.Optional;

/**
 * Notification types ({@code notification_type.code}). Every type is a row loaded by a migration
 * and is configured by the studio administrator: on/off, content and, for a timed type, how long
 * before the start it is sent.
 *
 * @param id the {@code notification_type.id}
 * @param timed whether the type is sent some time before a start ({@code notification_lead_time})
 * rather than right after an event
 * @param placeholders the {@code {{name}}} values its template can use
 */
public enum NotificationType {

	/** A current substitution the qualified, available trainer may take. */
	SUBSTITUTION_AVAILABLE((short) 13, false, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class or service; no participant data"),
			new Placeholder(Placeholder.DAY, "Day of the event in the studio time zone"),
			new Placeholder(Placeholder.TIME, "Start and end time"),
			new Placeholder(Placeholder.ROOM, "Names of the event's rooms"))),

	/**
	 * The trainer who asked for a substitute has one: the studio approved a claim, assigned a
	 * trainer itself, or a trainer took the event without the studio's approval.
	 */
	SUBSTITUTION_COVERED((short) 16, false, substitutionPlaceholders(true)),

	/** The studio approved the trainer's claim of a substitution, or assigned them to it directly. */
	SUBSTITUTION_ASSIGNED((short) 17, false, substitutionPlaceholders(false)),

	/**
	 * The studio turned down the trainer's claim of a substitution, or closed the request while the
	 * claim was waiting.
	 */
	SUBSTITUTION_CLAIM_REJECTED((short) 18, false, substitutionPlaceholders(false)),

	/** The studio closed the trainer's substitution request without a substitute: they keep the event. */
	SUBSTITUTION_CLOSED((short) 19, false, substitutionPlaceholders(false)),

	/** Reminder about a class or training the participant has an active reservation for. */
	CLASS_REMINDER((short) 1, true, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class or training"),
			new Placeholder(Placeholder.DAY, "Day of the class: \"dziś\", \"jutro\" or the weekday and date, e.g. \"wtorek 12.11\""),
			new Placeholder(Placeholder.TIME, "Start time in the studio time zone, e.g. \"18:00\""),
			new Placeholder(Placeholder.ROOM, "Room names, or \"studio\" when no room is assigned"),
			new Placeholder(Placeholder.LEAD_TIME, "How long before the start the reminder is sent, e.g. \"2 godz.\""))),

	/**
	 * Reminder that a pass is about to expire, sent before 9:00 on its last day. Not sent when the
	 * participant already has a following pass, no entries are left or the participant said they
	 * will not renew it.
	 */
	PASS_EXPIRING((short) 2, true, List.of(
			new Placeholder(Placeholder.PASS, "Name of the pass"),
			new Placeholder(Placeholder.VALID_UNTIL, "Last day of the pass, e.g. \"12.11.2026\""),
			new Placeholder(Placeholder.LEAD_TIME, "How long before 9:00 on the last day the reminder is sent, e.g. \"3 dni\""))),

	/**
	 * A booking used the last entry of a pass. Sent once per pass, and not when the participant
	 * already has a following pass or said they will not renew it.
	 */
	PASS_LAST_ENTRY_USED((short) 3, false, List.of(
			new Placeholder(Placeholder.PASS, "Name of the pass"),
			new Placeholder(Placeholder.VALID_UNTIL, "Last day of the pass, e.g. \"12.11.2026\""))),

	/**
	 * New messages in a conversation the recipient takes part in, sent right after each one is
	 * written to every other participant. One notification per conversation covers the messages the
	 * recipient has not read yet; each new message updates it.
	 */
	NEW_MESSAGE((short) 4, false, List.of(
			new Placeholder(Placeholder.SENDER, "Who wrote the unread messages, the latest writer first; in a group or class chat after the chat's name, e.g. \"Pilates · Anna Nowak, Ewa Lis\""),
			new Placeholder(Placeholder.COUNT, "How many unread messages, e.g. \"3 nowe wiadomości\""),
			new Placeholder(Placeholder.CONVERSATION, "Name of the conversation: the other person's name, or the group or class chat's name"),
			new Placeholder(Placeholder.TEXT, "The beginning of the latest message, at most 100 characters"))),

	/** A place held for the waiting participant until the confirmation deadline. */
	WAITLIST_PLACE_OFFERED((short) 5, false, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class"),
			new Placeholder(Placeholder.DAY, "Date of the class in the studio time zone"),
			new Placeholder(Placeholder.TIME, "Start time of the class"),
			new Placeholder(Placeholder.CONFIRM_UNTIL, "Date and time until which the place can be confirmed"))),

	/** A waiting participant has been automatically booked into a freed place. */
	WAITLIST_PLACE_GRANTED((short) 6, false, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class"),
			new Placeholder(Placeholder.DAY, "Date of the class in the studio time zone"),
			new Placeholder(Placeholder.TIME, "Start time of the class"))),

	/** The studio approved a trainer's time-off request, or recorded time off for the trainer. */
	TIME_OFF_APPROVED((short) 7, false, List.of(
			new Placeholder(Placeholder.TIME_OFF_KIND, "Kind of absence: \"Urlop\", \"Zwolnienie lekarskie\" or \"Inna niedostępność\""),
			new Placeholder(Placeholder.TIME_OFF_PERIOD, "When, in the studio time zone, e.g. \"19.11–20.11\" or \"17.11, 17:00–19:00\""),
			new Placeholder(Placeholder.NOTE, "\"Notatka studia: …\" with the administrator's note, or nothing"))),

	/** The studio rejected a trainer's time-off request. */
	TIME_OFF_REJECTED((short) 8, false, List.of(
			new Placeholder(Placeholder.TIME_OFF_KIND, "Kind of absence: \"Urlop\", \"Zwolnienie lekarskie\" or \"Inna niedostępność\""),
			new Placeholder(Placeholder.TIME_OFF_PERIOD, "When, in the studio time zone, e.g. \"19.11–20.11\" or \"17.11, 17:00–19:00\""),
			new Placeholder(Placeholder.NOTE, "\"Notatka studia: …\" with the administrator's note, or nothing"))),

	/** The studio cancelled a trainer's requested or approved time off. */
	TIME_OFF_CANCELLED((short) 9, false, List.of(
			new Placeholder(Placeholder.TIME_OFF_KIND, "Kind of absence: \"Urlop\", \"Zwolnienie lekarskie\" or \"Inna niedostępność\""),
			new Placeholder(Placeholder.TIME_OFF_PERIOD, "When, in the studio time zone, e.g. \"19.11–20.11\" or \"17.11, 17:00–19:00\""))),

	/**
	 * The time, the rooms or the staff of a class or training changed. Sent right after the change
	 * to the participants (to a child's guardians) and to the staff before and after the change.
	 */
	CLASS_CHANGED((short) 10, false, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class or training"),
			new Placeholder(Placeholder.DAY, "Day of the class after the change: \"dziś\", \"jutro\" or the weekday and date, e.g. \"wtorek 12.11\""),
			new Placeholder(Placeholder.TIME, "Start time after the change, e.g. \"18:00\""),
			new Placeholder(Placeholder.ROOM, "Room names after the change, or \"studio\" when no room is assigned"),
			new Placeholder(Placeholder.LEADS, "Lead trainers after the change, e.g. \"Anna Nowak\""),
			new Placeholder(Placeholder.CHANGES, "What changed, e.g. \"godzina 18:00–19:00 → 19:00–20:00, sala Sala 1 → Sala 2\"; for a trainer added to or removed from the class, that"))),

	/**
	 * A class or training was cancelled. Sent right after the cancellation to its participants (to a
	 * child's guardians) and to its staff; a class cancelled for too few participants is told to
	 * its staff by {@link #CLASS_AUTO_CANCELLED} instead.
	 */
	CLASS_CANCELLED((short) 11, false, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class or training"),
			new Placeholder(Placeholder.DAY, "Day of the class: \"dziś\", \"jutro\" or the weekday and date, e.g. \"wtorek 12.11\""),
			new Placeholder(Placeholder.TIME, "Start time, e.g. \"18:00\""),
			new Placeholder(Placeholder.ROOM, "Room names, or \"studio\" when no room is assigned"),
			new Placeholder(Placeholder.REASON, "Why it was cancelled, e.g. \"zbyt mało zapisanych osób\""))),

	/**
	 * A group class was cancelled automatically because fewer participants booked it than the
	 * minimum. Sent right after the cancellation to the staff of the class.
	 */
	CLASS_AUTO_CANCELLED((short) 12, false, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class"),
			new Placeholder(Placeholder.DAY, "Day of the class: \"dziś\", \"jutro\" or the weekday and date, e.g. \"wtorek 12.11\""),
			new Placeholder(Placeholder.TIME, "Start time, e.g. \"18:00\""),
			new Placeholder(Placeholder.ROOM, "Room names, or \"studio\" when no room is assigned"),
			new Placeholder(Placeholder.BOOKED, "How many participants booked the class, e.g. \"2\""),
			new Placeholder(Placeholder.MINIMUM, "How many participants the class needed, e.g. \"4\""))),

	/** A message the administrator wrote; its title and text come from the announcement, not a template. */
	ANNOUNCEMENT((short) 14, false, List.of()),

	/**
	 * Booking opened for a class the participant is interested in: they marked its service type, or
	 * took part in a class of that type in the last 60 days. Sent when booking opens to those who
	 * have not booked it or joined its waiting list (to a child's guardians), while it has a free
	 * place.
	 */
	CLASS_BOOKING_OPENED((short) 15, false, List.of(
			new Placeholder(Placeholder.CLASS, "Name of the class"),
			new Placeholder(Placeholder.DAY, "Day of the class: \"dziś\", \"jutro\" or the weekday and date, e.g. \"wtorek 12.11\""),
			new Placeholder(Placeholder.TIME, "Start time, e.g. \"18:00\""),
			new Placeholder(Placeholder.ROOM, "Room names, or \"studio\" when no room is assigned")));

	private final short id;

	private final boolean timed;

	private final List<Placeholder> placeholders;

	NotificationType(short id, boolean timed, List<Placeholder> placeholders) {
		this.id = id;
		this.timed = timed;
		this.placeholders = placeholders;
	}

	private static List<Placeholder> substitutionPlaceholders(boolean substitute) {
		var placeholders = new java.util.ArrayList<>(List.of(
				new Placeholder(Placeholder.CLASS, "Name of the class or service; no participant data"),
				new Placeholder(Placeholder.DAY, "Day of the event in the studio time zone, e.g. \"wt., 2.12\""),
				new Placeholder(Placeholder.TIME, "Start and end time, e.g. \"18:00–19:00\""),
				new Placeholder(Placeholder.ROOM, "Names of the event's rooms")));
		if (substitute) {
			placeholders.add(new Placeholder(Placeholder.SUBSTITUTE, "The trainer who takes the event, e.g. \"Anna Nowak\""));
		}
		else {
			placeholders.add(new Placeholder(Placeholder.NOTE, "\"Notatka studia: …\" with the administrator's note, or nothing"));
		}
		return List.copyOf(placeholders);
	}

	public short id() {
		return id;
	}

	public boolean timed() {
		return timed;
	}

	public List<Placeholder> placeholders() {
		return placeholders;
	}

	/** Whether the administrator configures the type in the notification settings. */
	public boolean configurable() {
		return this != ANNOUNCEMENT;
	}

	public static Optional<NotificationType> fromCode(String code) {
		for (NotificationType type : values()) {
			if (type.name().equals(code)) {
				return Optional.of(type);
			}
		}
		return Optional.empty();
	}

	/** The type with the {@code notification_type.id}, empty for a row the application does not know. */
	public static Optional<NotificationType> byId(short id) {
		for (NotificationType type : values()) {
			if (type.id == id) {
				return Optional.of(type);
			}
		}
		return Optional.empty();
	}

	/**
	 * A value a template can use as {@code {{name}}}. Names are Polish because the studio
	 * administrator, not a developer, writes the templates.
	 *
	 * @param name the Polish name used between the braces
	 * @param description what the backend puts there
	 */
	public record Placeholder(String name, String description) {

		/** Name of the class or training. */
		public static final String CLASS = "zajęcia";

		/** Day of the class. */
		public static final String DAY = "dzień";

		/** Start time. */
		public static final String TIME = "godzina";

		/** Room names. */
		public static final String ROOM = "sala";

		/** How long before the start the reminder is sent. */
		public static final String LEAD_TIME = "ile przed";

		/** Name of the pass. */
		public static final String PASS = "karnet";

		/** Last day of the pass. */
		public static final String VALID_UNTIL = "ważny do";
		/** The waiting-list offer's confirmation deadline in the studio time zone. */
		public static final String CONFIRM_UNTIL = "potwierdź do";

		/** Who wrote the unread messages. */
		public static final String SENDER = "od";

		/** Name of the conversation. */
		public static final String CONVERSATION = "rozmowa";

		/** The beginning of the latest message. */
		public static final String TEXT = "treść";

		/** How many unread messages. */
		public static final String COUNT = "ile";

		/** Kind of absence of a trainer. */
		public static final String TIME_OFF_KIND = "rodzaj";

		/** When the absence is. */
		public static final String TIME_OFF_PERIOD = "okres";

		/** The administrator's note on a decision. */
		public static final String NOTE = "notatka";

		/** Lead trainers of the class. */
		public static final String LEADS = "prowadzący";

		/** What changed in the class. */
		public static final String CHANGES = "zmiany";

		/** Why the class was cancelled. */
		public static final String REASON = "powód";

		/** How many participants booked the class. */
		public static final String BOOKED = "zapisanych";

		/** How many participants the class needed. */
		public static final String MINIMUM = "minimum";

		/** The trainer who takes a substitution. */
		public static final String SUBSTITUTE = "zastępca";

	}

}
