package studioforyou.pl.backend;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.not;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.BDDMockito.given;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.annotation.Transactional;

import studioforyou.pl.backend.communication.notification.NotificationRequest;
import studioforyou.pl.backend.communication.notification.NotificationRole;
import studioforyou.pl.backend.communication.notification.NotificationType;
import studioforyou.pl.backend.communication.notification.Notifications;
import studioforyou.pl.backend.communication.push.PushResult;
import studioforyou.pl.backend.communication.push.PushSender;

/**
 * A person's notification preferences per role and type (push and inbox), and how creating,
 * pushing and listing notifications follow them, against real PostgreSQL. Push sending is mocked.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Import(TestcontainersConfiguration.class)
@Transactional
class NotificationPreferenceTests {

	@Autowired
	private MockMvc mvc;

	@Autowired
	private JdbcClient jdbc;

	@Autowired
	private Notifications notifications;

	@MockitoBean
	private JwtDecoder jwtDecoder;

	@MockitoBean
	private PushSender pushSender;

	private UUID client;

	private UUID trainerClient;

	@BeforeEach
	void setUp() {
		given(pushSender.send(any())).willAnswer((call) -> PushResult.sent("msg-" + UUID.randomUUID()));
		client = addAccount("client", "CLIENT");
		addProfile(client, "Ala");
		trainerClient = addAccount("trainer-client", "CLIENT", "TRAINER");
		addProfile(trainerClient, "Karolina");
		addAccount("admin", "ADMIN");
	}

	// --- the preferences ---

	@Test
	void listsTheRoleTypesWithBothChannelsOnByDefault() throws Exception {
		mvc.perform(withToken(get("/api/v1/me/notification-preferences").param("role", "CLIENT"), "client"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.role").value("CLIENT"))
			.andExpect(jsonPath("$.items[*].type").value(contains("CLASS_REMINDER", "CLASS_CHANGED", "CLASS_CANCELLED",
					"WAITLIST_PLACE_OFFERED", "WAITLIST_PLACE_GRANTED", "CLASS_BOOKING_OPENED", "PASS_EXPIRING",
					"PASS_LAST_ENTRY_USED", "NEW_MESSAGE", "ANNOUNCEMENT")))
			.andExpect(jsonPath("$.items[*].push").value(not(hasItem(false))))
			.andExpect(jsonPath("$.items[*].inApp").value(not(hasItem(false))))
			.andExpect(jsonPath("$.items[0].leadTimesMinutes").value(contains(1440, 120)))
			.andExpect(jsonPath("$.items[1].leadTimesMinutes").isEmpty());
		mvc.perform(withToken(get("/api/v1/me/notification-preferences").param("role", "TRAINER"), "trainer-client"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.items[*].type").value(hasItem("SUBSTITUTION_AVAILABLE")))
			.andExpect(jsonPath("$.items[*].type").value(not(hasItem("CLASS_REMINDER"))));
	}

	@Test
	void leavesOutTypesTheStudioSwitchedOff() throws Exception {
		jdbc.sql("UPDATE notification_type SET is_enabled = FALSE WHERE code = 'CLASS_BOOKING_OPENED'").update();

		mvc.perform(withToken(get("/api/v1/me/notification-preferences").param("role", "CLIENT"), "client"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.items[*].type").value(not(hasItem("CLASS_BOOKING_OPENED"))));
	}

	@Test
	void onlyForARoleOfTheAccountInTheApp() throws Exception {
		mvc.perform(withToken(get("/api/v1/me/notification-preferences").param("role", "TRAINER"), "client"))
			.andExpect(status().isForbidden());
		mvc.perform(withToken(get("/api/v1/me/notification-preferences").param("role", "ADMIN"), "admin"))
			.andExpect(status().isForbidden());
		mvc.perform(get("/api/v1/me/notification-preferences").param("role", "CLIENT"))
			.andExpect(status().isUnauthorized());
	}

	@Test
	void changesTheGivenTypesOfOneRoleOnly() throws Exception {
		change("trainer-client", "CLIENT", "{\"items\":[{\"type\":\"NEW_MESSAGE\",\"push\":false,\"inApp\":true},"
				+ "{\"type\":\"CLASS_BOOKING_OPENED\",\"push\":false,\"inApp\":false}]}")
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.items[?(@.type == 'NEW_MESSAGE')].push").value(contains(false)))
			.andExpect(jsonPath("$.items[?(@.type == 'NEW_MESSAGE')].inApp").value(contains(true)))
			.andExpect(jsonPath("$.items[?(@.type == 'CLASS_BOOKING_OPENED')].inApp").value(contains(false)))
			.andExpect(jsonPath("$.items[?(@.type == 'CLASS_REMINDER')].push").value(contains(true)));

		// The trainer role keeps its own settings.
		mvc.perform(withToken(get("/api/v1/me/notification-preferences").param("role", "TRAINER"), "trainer-client"))
			.andExpect(jsonPath("$.items[?(@.type == 'NEW_MESSAGE')].push").value(contains(true)));

		// Switching back on keeps one row per channel.
		change("trainer-client", "CLIENT", "{\"items\":[{\"type\":\"NEW_MESSAGE\",\"push\":true,\"inApp\":true}]}")
			.andExpect(jsonPath("$.items[?(@.type == 'NEW_MESSAGE')].push").value(contains(true)));
		assertThat(jdbc.sql("""
				SELECT count(*) FROM notification_preference
				WHERE account_id = :id AND recipient_role = 'CLIENT' AND notification_type_id = 4
				""").param("id", trainerClient).query(Long.class).single()).isEqualTo(2);
	}

	@Test
	void rejectsATypeTheRoleDoesNotGetAndIncompleteChoices() throws Exception {
		change("client", "CLIENT", "{\"items\":[{\"type\":\"SUBSTITUTION_AVAILABLE\",\"push\":false,\"inApp\":true}]}")
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));
		change("client", "CLIENT", "{\"items\":[{\"type\":\"NEW_MESSAGE\",\"push\":false}]}")
			.andExpect(status().isBadRequest());
		change("client", "CLIENT", "{\"items\":[]}").andExpect(status().isBadRequest());
		change("client", "TRAINER", "{\"items\":[{\"type\":\"NEW_MESSAGE\",\"push\":false,\"inApp\":true}]}")
			.andExpect(status().isForbidden());
	}

	// --- notifications follow them ---

	@Test
	void withPushOffKeepsTheNotificationInTheInboxOnly() throws Exception {
		registerDevice("client", "token-client");
		change("client", "CLIENT", "{\"items\":[{\"type\":\"CLASS_CHANGED\",\"push\":false,\"inApp\":true}]}");

		assertThat(notifications.notifyNow(List.of(request(client, NotificationRole.CLIENT, "push-off")))).isEqualTo(1);

		verify(pushSender, never()).send(any());
		assertThat(deliveries(client)).containsExactly("SKIPPED");
		inbox("client").andExpect(jsonPath("$.items[*].type").value(contains("CLASS_CHANGED")));
	}

	@Test
	void withInboxOffPushesWithoutAnInboxEntry() throws Exception {
		registerDevice("client", "token-client");
		change("client", "CLIENT", "{\"items\":[{\"type\":\"CLASS_CHANGED\",\"push\":true,\"inApp\":false}]}");

		assertThat(notifications.notifyNow(List.of(request(client, NotificationRole.CLIENT, "inbox-off")))).isEqualTo(1);

		verify(pushSender, times(1)).send(any());
		assertThat(deliveries(client)).containsExactly("SENT");
		inbox("client").andExpect(jsonPath("$.items").isEmpty());
		mvc.perform(withToken(get("/api/v1/me/notifications/unread-count"), "client"))
			.andExpect(jsonPath("$.count").value(0));
	}

	@Test
	void withBothOffCreatesNothingAndOtherRolesStillGetIt() {
		change("trainer-client", "CLIENT", "{\"items\":[{\"type\":\"CLASS_CHANGED\",\"push\":false,\"inApp\":false}]}");

		assertThat(notifications.notifyNow(List.of(request(trainerClient, NotificationRole.CLIENT, "client"),
				request(trainerClient, NotificationRole.TRAINER, "trainer")))).isEqualTo(1);

		assertThat(jdbc.sql("SELECT recipient_role FROM notification WHERE recipient_id = :id")
			.param("id", trainerClient).query(String.class).list()).containsExactly("TRAINER");
	}

	@Test
	void anAnnouncementLeavesTheInboxOfThoseWhoSwitchedItOff() throws Exception {
		change("client", "CLIENT", "{\"items\":[{\"type\":\"ANNOUNCEMENT\",\"push\":true,\"inApp\":false}]}");

		mvc.perform(withToken(post("/api/v1/announcements"), "admin").contentType(MediaType.APPLICATION_JSON)
			.content("{\"audience\":\"PERSON\",\"accountId\":\"" + client + "\",\"title\":\"Grafik\",\"body\":\"Nowy grafik.\"}"))
			.andExpect(status().isCreated());

		assertThat(jdbc.sql("SELECT in_app FROM notification WHERE recipient_id = :id").param("id", client)
			.query(Boolean.class).single()).isFalse();
		inbox("client").andExpect(jsonPath("$.items").isEmpty());
	}

	// --- helpers ---

	private ResultActions change(String token, String role, String body) {
		try {
			return mvc.perform(withToken(put("/api/v1/me/notification-preferences").param("role", role), token)
				.contentType(MediaType.APPLICATION_JSON).content(body));
		}
		catch (Exception ex) {
			throw new IllegalStateException(ex);
		}
	}

	private ResultActions inbox(String token) throws Exception {
		return mvc.perform(withToken(get("/api/v1/me/notifications"), token)).andExpect(status().isOk());
	}

	private void registerDevice(String token, String deviceToken) throws Exception {
		mvc.perform(withToken(post("/api/v1/me/devices"), token).contentType(MediaType.APPLICATION_JSON)
			.content("{\"token\": \"" + deviceToken + "\", \"platform\": \"ANDROID\"}"))
			.andExpect(status().is2xxSuccessful());
	}

	private NotificationRequest request(UUID account, NotificationRole role, String key) {
		Map<String, String> values = Map.of(NotificationType.Placeholder.CLASS, "Pilates",
				NotificationType.Placeholder.DAY, "jutro", NotificationType.Placeholder.TIME, "18:00",
				NotificationType.Placeholder.ROOM, "Sala 1");
		return new NotificationRequest(NotificationType.CLASS_CHANGED, account, role, null, null,
				"CLASS_CHANGED:test:" + key + ":" + account, values, Map.of("eventId", UUID.randomUUID().toString()),
				Instant.now());
	}

	private List<String> deliveries(UUID account) {
		return jdbc.sql("""
				SELECT d.status FROM notification_delivery d
				JOIN notification n ON n.id = d.notification_id
				WHERE n.recipient_id = :id
				""").param("id", account).query(String.class).list();
	}

	private UUID addAccount(String name, String... roles) {
		UUID id = jdbc.sql("INSERT INTO account (email, status) VALUES (:email, 'ACTIVE') RETURNING id")
			.param("email", name + "@preferences.example.com").query(UUID.class).single();
		jdbc.sql("INSERT INTO identity_link (account_id, provider, external_uid) VALUES (:id, 'FIREBASE', :uid)")
			.param("id", id).param("uid", "preferences-" + name).update();
		for (String role : roles) {
			jdbc.sql("INSERT INTO account_role (account_id, role_id) SELECT :id, id FROM role WHERE code = :code")
				.param("id", id).param("code", role).update();
		}
		given(jwtDecoder.decode(name)).willReturn(Jwt.withTokenValue(name).header("alg", "RS256")
			.subject("preferences-" + name).build());
		return id;
	}

	private void addProfile(UUID account, String firstName) {
		jdbc.sql("""
				INSERT INTO customer_profile (account_id, kind, first_name, last_name)
				VALUES (:account, 'ADULT', :firstName, 'Tester')
				""").param("account", account).param("firstName", firstName).update();
	}

	private static MockHttpServletRequestBuilder withToken(MockHttpServletRequestBuilder request, String token) {
		return request.header("Authorization", "Bearer " + token);
	}

}
