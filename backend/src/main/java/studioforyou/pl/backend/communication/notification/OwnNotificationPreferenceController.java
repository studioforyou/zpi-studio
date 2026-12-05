package studioforyou.pl.backend.communication.notification;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import studioforyou.pl.backend.communication.notification.NotificationPreferences.Channels;
import studioforyou.pl.backend.identity.AccountRoles;
import studioforyou.pl.backend.shared.api.AccountAuthentication;
import studioforyou.pl.backend.shared.api.ApiException;
import studioforyou.pl.backend.shared.api.ApiProblem;
import studioforyou.pl.backend.shared.api.ErrorCode;

/**
 * The signed-in person's choice, per notification type of a role, whether it is pushed to the phone
 * screen and whether it is kept in the app's inbox.
 */
@RestController
@RequestMapping("/api/v1/me/notification-preferences")
@Tag(name = "communication")
class OwnNotificationPreferenceController {

	private static final String ROLE_DESCRIPTION = "The role whose notifications these are: CLIENT or TRAINER. "
			+ "The account must have it.";

	/** The types each app role gets, in the order the app shows them. */
	static final Map<NotificationRole, List<NotificationType>> TYPES = Map.of(
			NotificationRole.CLIENT, List.of(NotificationType.CLASS_REMINDER, NotificationType.CLASS_CHANGED,
					NotificationType.CLASS_CANCELLED, NotificationType.WAITLIST_PLACE_OFFERED,
					NotificationType.WAITLIST_PLACE_GRANTED, NotificationType.CLASS_BOOKING_OPENED,
					NotificationType.PASS_EXPIRING, NotificationType.PASS_LAST_ENTRY_USED, NotificationType.NEW_MESSAGE,
					NotificationType.ANNOUNCEMENT),
			NotificationRole.TRAINER, List.of(NotificationType.CLASS_CHANGED, NotificationType.CLASS_CANCELLED,
					NotificationType.CLASS_AUTO_CANCELLED, NotificationType.SUBSTITUTION_AVAILABLE,
					NotificationType.SUBSTITUTION_COVERED, NotificationType.SUBSTITUTION_ASSIGNED,
					NotificationType.SUBSTITUTION_CLAIM_REJECTED, NotificationType.SUBSTITUTION_CLOSED,
					NotificationType.TIME_OFF_APPROVED, NotificationType.TIME_OFF_REJECTED,
					NotificationType.TIME_OFF_CANCELLED, NotificationType.NEW_MESSAGE, NotificationType.ANNOUNCEMENT));

	private final NotificationPreferences preferences;

	private final NotificationStore store;

	private final AccountRoles accountRoles;

	OwnNotificationPreferenceController(NotificationPreferences preferences, NotificationStore store,
			AccountRoles accountRoles) {
		this.preferences = preferences;
		this.store = store;
		this.accountRoles = accountRoles;
	}

	@GetMapping
	@Operation(summary = "List my notification preferences", operationId = "listOwnNotificationPreferences",
			description = "Every notification type the role gets and the studio sends, with its channels. "
					+ "A type the person has not changed uses both.")
	@ApiResponse(responseCode = "200", description = "The preferences, in the order the app shows them.")
	@ApiResponse(responseCode = "403", description = "ACCESS_DENIED: the account does not have the role.",
			content = @Content(mediaType = "application/problem+json", schema = @Schema(implementation = ApiProblem.class)))
	NotificationPreferencesResponse list(@Parameter(description = ROLE_DESCRIPTION) @RequestParam NotificationRole role,
			AccountAuthentication authentication) {
		UUID account = authentication.requireActiveAccountId();
		requireRole(account, role);
		return response(account, role);
	}

	@PutMapping
	@Operation(summary = "Change my notification preferences", operationId = "updateOwnNotificationPreferences",
			description = "Sets the channels of the given types; the other types keep theirs. With both channels off "
					+ "a notification of the type is not created at all. Takes effect for notifications created or "
					+ "pushed from now on.")
	@ApiResponse(responseCode = "200", description = "All the role's preferences after the change.")
	@ApiResponse(responseCode = "400", description = "VALIDATION_FAILED: a type the role does not get.",
			content = @Content(mediaType = "application/problem+json", schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "403", description = "ACCESS_DENIED: the account does not have the role.",
			content = @Content(mediaType = "application/problem+json", schema = @Schema(implementation = ApiProblem.class)))
	NotificationPreferencesResponse update(@Parameter(description = ROLE_DESCRIPTION) @RequestParam NotificationRole role,
			@Valid @RequestBody UpdateNotificationPreferencesRequest request, AccountAuthentication authentication) {
		UUID account = authentication.requireActiveAccountId();
		requireRole(account, role);
		List<NotificationType> allowed = TYPES.getOrDefault(role, List.of());
		Map<NotificationType, Channels> choices = new LinkedHashMap<>();
		for (PreferenceChange change : request.items()) {
			if (!allowed.contains(change.type())) {
				throw new ApiException(ErrorCode.VALIDATION_FAILED,
						"The role " + role + " does not get notifications of type " + change.type() + ".");
			}
			choices.put(change.type(), new Channels(change.push(), change.inApp()));
		}
		preferences.save(account, role, choices);
		return response(account, role);
	}

	private void requireRole(UUID account, NotificationRole role) {
		Set<String> roles = accountRoles.rolesOf(List.of(account)).getOrDefault(account, Set.of());
		if (!TYPES.containsKey(role) || !roles.contains(role.name())) {
			throw new ApiException(ErrorCode.ACCESS_DENIED, "The account has no " + role + " role in the app.");
		}
	}

	private NotificationPreferencesResponse response(UUID account, NotificationRole role) {
		List<NotificationType> types = TYPES.get(role).stream()
			.filter((type) -> !type.configurable() || store.settings(type).enabled())
			.toList();
		Map<NotificationType, Channels> channels = preferences.of(account, role, types);
		return new NotificationPreferencesResponse(role, types.stream()
			.map((type) -> new NotificationPreference(type, channels.get(type).push(), channels.get(type).inApp(),
					type.timed() ? store.leadTimes(type) : List.of()))
			.toList());
	}

	/**
	 * @param role the role these preferences belong to
	 * @param items the types the studio sends to the role, in the order the app shows them
	 */
	record NotificationPreferencesResponse(NotificationRole role, List<NotificationPreference> items) {
	}

	/**
	 * @param type the notification type
	 * @param push whether it is shown on the phone screen
	 * @param inApp whether it is kept in the app's inbox
	 * @param leadTimesMinutes for a reminder: how long before the start the studio sends it, longest first
	 */
	record NotificationPreference(NotificationType type, boolean push, boolean inApp,
			@Schema(description = "For a reminder: minutes before the start, longest first; empty otherwise.")
			List<Integer> leadTimesMinutes) {
	}

	/** @param items the types to change, each with both channels */
	record UpdateNotificationPreferencesRequest(@NotEmpty @Size(max = 50) List<@NotNull @Valid PreferenceChange> items) {
	}

	record PreferenceChange(@NotNull NotificationType type, @NotNull Boolean push, @NotNull Boolean inApp) {
	}

}
