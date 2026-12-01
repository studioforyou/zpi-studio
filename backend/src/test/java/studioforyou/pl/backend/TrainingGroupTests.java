package studioforyou.pl.backend;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.mockito.BDDMockito.given;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.AfterEach;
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

import studioforyou.pl.backend.booking.GroupAutoBooking;

/**
 * Administrators manage fixed groups, their members and the series of their classes, and members
 * are booked on the group's classes automatically (#109). Firebase ID tokens are mocked at the
 * {@link JwtDecoder}; requests run in their own transactions and the data is removed after each
 * test.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Import(TestcontainersConfiguration.class)
class TrainingGroupTests {

	private static final String ADMIN_TOKEN = "training-group-admin-token";

	private static final String CLIENT_TOKEN = "training-group-client-token";

	private static final String EMAIL_DOMAIN = "@training-group.test";

	private static final String LAST_NAME = "Grupowa-";

	private static final String GROUPS = "/api/v1/training-groups";

	private static final ZoneId ZONE = ZoneId.of("Europe/Warsaw");

	@Autowired
	private MockMvc mvc;

	@Autowired
	private JdbcClient jdbc;

	@Autowired
	private GroupAutoBooking autoBooking;

	@MockitoBean
	private JwtDecoder jwtDecoder;

	private UUID admin;

	private UUID client;

	private UUID ola;

	private UUID jan;

	private UUID service;

	private UUID otherService;

	private UUID personalService;

	private UUID product;

	private UUID variant;

	private Instant now;

	private int studioWeeks;

	private UUID ownStudio;

	@BeforeEach
	void setUp() {
		now = Instant.now().truncatedTo(ChronoUnit.SECONDS);
		admin = account("admin", "ADMIN", ADMIN_TOKEN);
		client = account("client", "CLIENT", CLIENT_TOKEN);
		ola = customer(client, "Ola", "Nowak");
		jan = customer(account("other", "CLIENT", null), "Jan", "Adamski");
		service = service("training-group-pole", "GROUP_CLASS");
		otherService = service("training-group-yoga", "GROUP_CLASS");
		personalService = service("training-group-personal", "PERSONAL_TRAINING");
		product = jdbc.sql("""
				INSERT INTO pass_product (name, kind, audience) VALUES ('training-group-pass', 'ENTRY_PASS', 'ANY') RETURNING id
				""").query(UUID.class).single();
		variant = jdbc.sql("""
				INSERT INTO pass_product_variant (product_id, entries_count, validity_days, price)
				VALUES (:product, 8, 60, 120) RETURNING id
				""").param("product", product).query(UUID.class).single();
		jdbc.sql("INSERT INTO pass_product_service (product_id, service_type_id) VALUES (:product, :service)")
			.param("product", product).param("service", service).update();
		// The default horizon is a column of the studio row, which only seeded databases have.
		if (jdbc.sql("SELECT count(*) FROM studio").query(Integer.class).single() == 0) {
			ownStudio = jdbc.sql("INSERT INTO studio (name) VALUES ('training-group-studio') RETURNING id")
				.query(UUID.class).single();
		}
		studioWeeks = jdbc.sql("SELECT group_auto_book_weeks FROM studio ORDER BY id LIMIT 1").query(Integer.class)
			.single();
	}

	@AfterEach
	void cleanUp() {
		jdbc.sql("UPDATE studio SET group_auto_book_weeks = :weeks").param("weeks", studioWeeks).update();
		if (ownStudio != null) {
			jdbc.sql("DELETE FROM studio WHERE id = :id").param("id", ownStudio).update();
		}
		String services = "SELECT id FROM service_type WHERE name LIKE 'training-group-%'";
		String events = "SELECT id FROM schedule_event WHERE service_type_id IN (" + services + ")";
		String reservations = "SELECT id FROM reservation WHERE event_id IN (" + events + ")";
		String groups = "SELECT id FROM training_group WHERE service_type_id IN (" + services + ")";
		String series = "SELECT id FROM recurrence_series WHERE service_type_id IN (" + services + ")";
		String accounts = "SELECT id FROM account WHERE email LIKE '%" + EMAIL_DOMAIN + "'";
		PassNotificationCleanup.deleteNotifications(jdbc, accounts);
		jdbc.sql("DELETE FROM audit_log WHERE entity_id IN (" + reservations + ") OR entity_id IN (" + groups
				+ ") OR entity_id IN (" + series + ") OR entity_id IN (SELECT id FROM group_membership WHERE group_id IN ("
				+ groups + ")) OR action = 'GROUP_AUTO_BOOK_WEEKS_CHANGED'").update();
		jdbc.sql("DELETE FROM pass_ledger WHERE pass_id IN (SELECT id FROM customer_pass WHERE variant_id = :variant)")
			.param("variant", variant).update();
		jdbc.sql("DELETE FROM waitlist_entry WHERE event_id IN (" + events + ")").update();
		jdbc.sql("DELETE FROM reservation WHERE event_id IN (" + events + ")").update();
		jdbc.sql("DELETE FROM schedule_event WHERE service_type_id IN (" + services + ")").update();
		jdbc.sql("DELETE FROM recurrence_series WHERE service_type_id IN (" + services + ")").update();
		jdbc.sql("DELETE FROM group_membership WHERE group_id IN (" + groups + ")").update();
		jdbc.sql("DELETE FROM booking_policy WHERE training_group_id IN (" + groups + ") OR service_type_id IN ("
				+ services + ")").update();
		jdbc.sql("DELETE FROM training_group WHERE service_type_id IN (" + services + ")").update();
		jdbc.sql("DELETE FROM customer_pass WHERE variant_id = :variant").param("variant", variant).update();
		jdbc.sql("DELETE FROM pass_product_service WHERE product_id = :product").param("product", product).update();
		jdbc.sql("DELETE FROM pass_product_variant WHERE id = :variant").param("variant", variant).update();
		jdbc.sql("DELETE FROM pass_product WHERE id = :product").param("product", product).update();
		jdbc.sql("DELETE FROM service_type WHERE name LIKE 'training-group-%'").update();
		jdbc.sql("DELETE FROM customer_profile WHERE last_name LIKE '" + LAST_NAME + "%'").update();
		jdbc.sql("DELETE FROM account_role WHERE account_id IN (" + accounts + ")").update();
		jdbc.sql("DELETE FROM identity_link WHERE account_id IN (" + accounts + ")").update();
		jdbc.sql("DELETE FROM account WHERE email LIKE '%" + EMAIL_DOMAIN + "'").update();
	}

	@Test
	void anAdministratorCreatesChangesDeactivatesAndReactivatesAGroup() throws Exception {
		String body = perform(post(GROUPS).contentType(MediaType.APPLICATION_JSON).content("""
				{"name":"  Pole wt 18:00  ","serviceTypeId":"%s"}
				""".formatted(service)), ADMIN_TOKEN)
			.andExpect(status().isCreated())
			.andExpect(jsonPath("$.name").value("Pole wt 18:00"))
			.andExpect(jsonPath("$.serviceTypeId").value(service.toString()))
			.andExpect(jsonPath("$.isActive").value(true))
			.andExpect(jsonPath("$.autoBookWeeks").doesNotExist())
			.andExpect(jsonPath("$.effectiveAutoBookWeeks").value(studioWeeks))
			.andExpect(jsonPath("$.memberCount").value(0))
			.andExpect(jsonPath("$.slots", hasSize(0)))
			.andReturn().getResponse().getContentAsString();
		UUID group = UUID.fromString(JsonPath.read(body, "$.id"));

		// Names are unique among active groups, regardless of letter case.
		perform(post(GROUPS).contentType(MediaType.APPLICATION_JSON).content("""
				{"name":"pole WT 18:00","serviceTypeId":"%s"}
				""".formatted(otherService)), ADMIN_TOKEN)
			.andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("TRAINING_GROUP_NAME_ALREADY_USED"));
		perform(post(GROUPS).contentType(MediaType.APPLICATION_JSON).content("""
				{"name":"Personal","serviceTypeId":"%s"}
				""".formatted(personalService)), ADMIN_TOKEN)
			.andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));
		perform(post(GROUPS).contentType(MediaType.APPLICATION_JSON).content("""
				{"name":"Za daleko","serviceTypeId":"%s","autoBookWeeks":13}
				""".formatted(service)), ADMIN_TOKEN)
			.andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));

		perform(put(GROUPS + "/" + group).contentType(MediaType.APPLICATION_JSON).content("""
				{"name":"Pole wtorek","autoBookWeeks":2}
				"""), ADMIN_TOKEN)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.name").value("Pole wtorek"))
			.andExpect(jsonPath("$.autoBookWeeks").value(2))
			.andExpect(jsonPath("$.effectiveAutoBookWeeks").value(2));

		perform(put(GROUPS + "/" + group + "/status").contentType(MediaType.APPLICATION_JSON)
			.content("{\"isActive\":false}"), ADMIN_TOKEN)
			.andExpect(status().isOk()).andExpect(jsonPath("$.isActive").value(false));
		perform(get(GROUPS).param("isActive", "true"), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.items[?(@.id == '%s')]".formatted(group)).isEmpty());
		perform(post(GROUPS + "/" + group + "/members").contentType(MediaType.APPLICATION_JSON)
			.content("{\"customerId\":\"%s\"}".formatted(ola)), ADMIN_TOKEN)
			.andExpect(status().isUnprocessableContent()).andExpect(jsonPath("$.code").value("TRAINING_GROUP_INACTIVE"));

		// Another active group took the name meanwhile.
		perform(post(GROUPS).contentType(MediaType.APPLICATION_JSON).content("""
				{"name":"Pole wtorek","serviceTypeId":"%s"}
				""".formatted(service)), ADMIN_TOKEN).andExpect(status().isCreated());
		perform(put(GROUPS + "/" + group + "/status").contentType(MediaType.APPLICATION_JSON)
			.content("{\"isActive\":true}"), ADMIN_TOKEN)
			.andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("TRAINING_GROUP_NAME_ALREADY_USED"));

		assertThat(jdbc.sql("SELECT action FROM audit_log WHERE entity_id = :id ORDER BY id").param("id", group)
			.query(String.class).list())
			.containsExactly("TRAINING_GROUP_CREATED", "TRAINING_GROUP_CHANGED", "TRAINING_GROUP_DEACTIVATED");
	}

	@Test
	void aNewMemberIsBookedOnTheGroupsClassesWithinTheHorizonOnTheirPass() throws Exception {
		UUID group = group("Pole auto", 2);
		UUID soon = groupEvent(group, now.plus(Duration.ofDays(3)), 10);
		UUID nextWeek = groupEvent(group, now.plus(Duration.ofDays(10)), 10);
		UUID beyond = groupEvent(group, now.plus(Duration.ofDays(15)), 10);
		UUID past = groupEvent(group, now.minus(Duration.ofDays(1)), 10);
		UUID pass = pass(ola, 8);

		addMember(group, ola).andExpect(status().isCreated())
			.andExpect(jsonPath("$.autoBook").value(true))
			.andExpect(jsonPath("$.lastName").value(LAST_NAME + "Nowak"))
			.andExpect(jsonPath("$.joinedOn").value(today().toString()));

		assertThat(activeSources(ola)).containsExactlyInAnyOrder(soon + " GROUP_AUTO", nextWeek + " GROUP_AUTO");
		assertThat(balance(pass)).isEqualTo(6);
		assertThat(activeSources(ola)).doesNotContain(beyond + " GROUP_AUTO", past + " GROUP_AUTO");
		assertThat(jdbc.sql("SELECT booked_by FROM reservation WHERE event_id = :event").param("event", soon)
			.query(UUID.class).single()).isEqualTo(admin);
		perform(get(GROUPS + "/" + group), ADMIN_TOKEN).andExpect(jsonPath("$.memberCount").value(1));

		// Running again books nothing more.
		assertThat(autoBooking.bookDue(now)).isZero();
		addMember(group, ola).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("ALREADY_GROUP_MEMBER"));

		perform(get(GROUPS + "/" + group + "/auto-booking"), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.autoBookWeeks").value(2))
			.andExpect(jsonPath("$.classes", hasSize(2)))
			.andExpect(jsonPath("$.classes[0].eventId").value(soon.toString()))
			.andExpect(jsonPath("$.classes[0].booked").value(1))
			.andExpect(jsonPath("$.members[0].customerId").value(ola.toString()))
			.andExpect(jsonPath("$.members[0].cells[0].state").value("BOOKED"))
			.andExpect(jsonPath("$.members[0].cells[0].source").value("GROUP_AUTO"));
	}

	@Test
	void aMemberWithoutAPassOrPlaceIsMissingUntilTheyCanBeBookedAndACancelledClassIsNotBookedAgain() throws Exception {
		UUID group = group("Pole braki", null);
		UUID full = groupEvent(group, now.plus(Duration.ofDays(2)), 1);
		UUID open = groupEvent(group, now.plus(Duration.ofDays(4)), 10);
		reserve(full, jan, "SELF");

		addMember(group, ola).andExpect(status().isCreated());
		assertThat(activeSources(ola)).isEmpty();
		perform(get(GROUPS + "/" + group + "/auto-booking"), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.members[0].cells[0].state").value("MISSING"))
			.andExpect(jsonPath("$.members[0].cells[0].reason").value("CLASS_FULL"))
			.andExpect(jsonPath("$.members[0].cells[1].state").value("MISSING"))
			.andExpect(jsonPath("$.members[0].cells[1].reason").value("NO_ELIGIBLE_PASS"));
		perform(get(GROUPS + "/auto-booking"), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.items[?(@.trainingGroupId == '%s')].membersMissing".formatted(group)).value(1))
			.andExpect(jsonPath("$.items[?(@.trainingGroupId == '%s')].missingPlaces".formatted(group)).value(2));

		// After buying a pass the next run books the class with a free place.
		UUID pass = pass(ola, 8);
		assertThat(autoBooking.bookDue(now)).isEqualTo(1);
		assertThat(activeSources(ola)).containsExactly(open + " GROUP_AUTO");

		// The member cancels the class themselves: it is not booked again.
		jdbc.sql("""
				UPDATE reservation SET status = 'CANCELLED', cancelled_at = now(), cancel_kind = 'IN_TIME'
				WHERE event_id = :event AND customer_id = :customer
				""").param("event", open).param("customer", ola).update();
		jdbc.sql("UPDATE customer_pass SET entries_remaining = entries_remaining + 1 WHERE id = :id").param("id", pass)
			.update();
		assertThat(autoBooking.bookDue(now)).isZero();
		perform(get(GROUPS + "/" + group + "/auto-booking"), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.members[0].cells[1].state").value("CANCELLED"));
	}

	@Test
	void aMemberWhoLeavesLosesTheirAutomaticPlacesWithEntriesReturnedButKeepsTheirOwn() throws Exception {
		UUID group = group("Pole odejście", null);
		UUID first = groupEvent(group, now.plus(Duration.ofDays(2)), 10);
		UUID second = groupEvent(group, now.plus(Duration.ofDays(9)), 10);
		UUID own = groupEvent(group, now.plus(Duration.ofDays(16)), 10);
		UUID pass = pass(ola, 8);
		reserve(own, ola, "SELF");

		UUID membership = UUID.fromString(JsonPath.read(addMember(group, ola).andExpect(status().isCreated())
			.andReturn().getResponse().getContentAsString(), "$.membershipId"));
		assertThat(activeSources(ola)).containsExactlyInAnyOrder(first + " GROUP_AUTO", second + " GROUP_AUTO",
				own + " SELF");
		assertThat(balance(pass)).isEqualTo(6);

		perform(delete(GROUPS + "/" + group + "/members/" + membership), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.leftOn").value(today().toString()));

		assertThat(activeSources(ola)).containsExactly(own + " SELF");
		assertThat(balance(pass)).isEqualTo(8);
		assertThat(jdbc.sql("SELECT DISTINCT cancel_kind FROM reservation WHERE status = 'CANCELLED' AND customer_id = :c")
			.param("c", ola).query(String.class).list()).containsExactly("STUDIO");
		perform(get(GROUPS + "/" + group + "/members"), ADMIN_TOKEN).andExpect(jsonPath("$.items", hasSize(0)));
		perform(get(GROUPS + "/" + group + "/members").param("includeFormer", "true"), ADMIN_TOKEN)
			.andExpect(jsonPath("$.items", hasSize(1)));
		perform(delete(GROUPS + "/" + group + "/members/" + membership), ADMIN_TOKEN).andExpect(status().isNotFound());

		// Joining again books them again, also on the classes cancelled when they left.
		addMember(group, ola).andExpect(status().isCreated());
		assertThat(activeSources(ola)).containsExactlyInAnyOrder(first + " GROUP_AUTO", second + " GROUP_AUTO",
				own + " SELF");
	}

	@Test
	void aMemberWithoutAutomaticBookingIsNotBookedUntilItIsSwitchedOn() throws Exception {
		UUID group = group("Pole ręcznie", null);
		UUID event = groupEvent(group, now.plus(Duration.ofDays(2)), 10);
		pass(ola, 8);

		String body = perform(post(GROUPS + "/" + group + "/members").contentType(MediaType.APPLICATION_JSON)
			.content("{\"customerId\":\"%s\",\"autoBook\":false}".formatted(ola)), ADMIN_TOKEN)
			.andExpect(status().isCreated()).andExpect(jsonPath("$.autoBook").value(false))
			.andReturn().getResponse().getContentAsString();
		UUID membership = UUID.fromString(JsonPath.read(body, "$.membershipId"));
		assertThat(activeSources(ola)).isEmpty();
		perform(get(GROUPS + "/" + group + "/auto-booking"), ADMIN_TOKEN)
			.andExpect(jsonPath("$.members[0].cells[0].state").value("NOT_BOOKED"));

		perform(put(GROUPS + "/" + group + "/members/" + membership).contentType(MediaType.APPLICATION_JSON)
			.content("{\"autoBook\":true}"), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.autoBook").value(true));
		assertThat(activeSources(ola)).containsExactly(event + " GROUP_AUTO");

		// A future member is not booked before their first day.
		UUID later = groupEvent(group, now.plus(Duration.ofDays(1)), 10);
		pass(jan, 8);
		perform(post(GROUPS + "/" + group + "/members").contentType(MediaType.APPLICATION_JSON)
			.content("{\"customerId\":\"%s\",\"joinedOn\":\"%s\"}".formatted(jan, today().plusDays(2))), ADMIN_TOKEN)
			.andExpect(status().isCreated());
		assertThat(activeSources(jan)).doesNotContain(later + " GROUP_AUTO");
	}

	@Test
	void linkingASeriesMakesItsComingOccurrencesClassesOfTheGroupAndBooksItsMembers() throws Exception {
		UUID group = group("Pole cykl", null);
		UUID otherGroup = group("Pole inna", null);
		pass(ola, 8);
		addMember(group, ola).andExpect(status().isCreated());
		UUID series = series(service, null);
		UUID done = seriesEvent(series, now.minus(Duration.ofDays(5)));
		UUID next = seriesEvent(series, now.plus(Duration.ofDays(2)));
		UUID after = seriesEvent(series, now.plus(Duration.ofDays(9)));
		UUID yogaSeries = series(otherService, null);

		perform(get(GROUPS + "/" + group + "/series/candidates"), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.items[?(@.seriesId == '%s')]".formatted(series)).isNotEmpty())
			.andExpect(jsonPath("$.items[?(@.seriesId == '%s')]".formatted(yogaSeries)).isEmpty());
		perform(put(GROUPS + "/" + group + "/series/" + series), ADMIN_TOKEN).andExpect(status().isOk())
			.andExpect(jsonPath("$.trainingGroupId").value(group.toString()))
			.andExpect(jsonPath("$.trainingGroupName").value("Pole cykl"));
		perform(put(GROUPS + "/" + group + "/series/" + series), ADMIN_TOKEN).andExpect(status().isOk());

		assertThat(eventGroup(done)).isNull();
		assertThat(eventGroup(next)).isEqualTo(group);
		assertThat(eventGroup(after)).isEqualTo(group);
		assertThat(activeSources(ola)).containsExactlyInAnyOrder(next + " GROUP_AUTO", after + " GROUP_AUTO");
		perform(get(GROUPS + "/" + group), ADMIN_TOKEN).andExpect(jsonPath("$.slots", hasSize(1)))
			.andExpect(jsonPath("$.slots[0].seriesId").value(series.toString()));
		perform(get(GROUPS + "/" + group + "/series"), ADMIN_TOKEN).andExpect(jsonPath("$.items", hasSize(1)));

		perform(put(GROUPS + "/" + otherGroup + "/series/" + series), ADMIN_TOKEN).andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("SERIES_IN_OTHER_GROUP"));
		perform(put(GROUPS + "/" + group + "/series/" + yogaSeries), ADMIN_TOKEN)
			.andExpect(status().isUnprocessableContent()).andExpect(jsonPath("$.code").value("SERIES_SERVICE_MISMATCH"));
		perform(put(GROUPS + "/" + group + "/series/" + UUID.randomUUID()), ADMIN_TOKEN).andExpect(status().isNotFound());

		perform(delete(GROUPS + "/" + group + "/series/" + series), ADMIN_TOKEN).andExpect(status().isNoContent());
		assertThat(eventGroup(next)).isNull();
		assertThat(activeSources(ola)).hasSize(2);
		perform(delete(GROUPS + "/" + group + "/series/" + series), ADMIN_TOKEN).andExpect(status().isNotFound());
		assertThat(jdbc.sql("SELECT count(*) FROM audit_log WHERE entity_id = :id AND action = 'SERIES_GROUP_CHANGED'")
			.param("id", series).query(Integer.class).single()).isEqualTo(2);
	}

	@Test
	void theStudiosDefaultHorizonAppliesToGroupsWithoutTheirOwn() throws Exception {
		UUID group = group("Pole domyślne", null);
		pass(ola, 8);
		perform(put(GROUPS + "/settings").contentType(MediaType.APPLICATION_JSON).content("{\"autoBookWeeks\":1}"),
				ADMIN_TOKEN)
			.andExpect(status().isOk()).andExpect(jsonPath("$.autoBookWeeks").value(1));
		UUID inside = groupEvent(group, now.plus(Duration.ofDays(5)), 10);
		UUID outside = groupEvent(group, now.plus(Duration.ofDays(9)), 10);
		addMember(group, ola).andExpect(status().isCreated());
		assertThat(activeSources(ola)).containsExactly(inside + " GROUP_AUTO");

		perform(put(GROUPS + "/settings").contentType(MediaType.APPLICATION_JSON).content("{\"autoBookWeeks\":2}"),
				ADMIN_TOKEN)
			.andExpect(status().isOk());
		perform(get(GROUPS + "/settings"), ADMIN_TOKEN).andExpect(jsonPath("$.autoBookWeeks").value(2));
		assertThat(activeSources(ola)).containsExactlyInAnyOrder(inside + " GROUP_AUTO", outside + " GROUP_AUTO");
		perform(put(GROUPS + "/settings").contentType(MediaType.APPLICATION_JSON).content("{\"autoBookWeeks\":0}"),
				ADMIN_TOKEN)
			.andExpect(status().isBadRequest());
	}

	@Test
	void onlyAdministratorsManageGroups() throws Exception {
		UUID group = group("Pole tylko admin", null);
		perform(get(GROUPS), CLIENT_TOKEN).andExpect(status().isForbidden());
		perform(post(GROUPS).contentType(MediaType.APPLICATION_JSON)
			.content("{\"name\":\"x\",\"serviceTypeId\":\"%s\"}".formatted(service)), CLIENT_TOKEN)
			.andExpect(status().isForbidden());
		perform(post(GROUPS + "/" + group + "/members").contentType(MediaType.APPLICATION_JSON)
			.content("{\"customerId\":\"%s\"}".formatted(ola)), CLIENT_TOKEN).andExpect(status().isForbidden());
		perform(get(GROUPS + "/" + group + "/auto-booking"), CLIENT_TOKEN).andExpect(status().isForbidden());
		perform(put(GROUPS + "/settings").contentType(MediaType.APPLICATION_JSON).content("{\"autoBookWeeks\":3}"),
				CLIENT_TOKEN)
			.andExpect(status().isForbidden());
		perform(get(GROUPS + "/" + UUID.randomUUID()), ADMIN_TOKEN).andExpect(status().isNotFound());
		perform(get(GROUPS + "/" + UUID.randomUUID() + "/auto-booking"), ADMIN_TOKEN).andExpect(status().isNotFound());
	}

	private ResultActions addMember(UUID group, UUID customer) throws Exception {
		return perform(post(GROUPS + "/" + group + "/members").contentType(MediaType.APPLICATION_JSON)
			.content("{\"customerId\":\"%s\"}".formatted(customer)), ADMIN_TOKEN);
	}

	private UUID group(String name, Integer weeks) {
		return jdbc.sql("""
				INSERT INTO training_group (name, service_type_id, auto_book_weeks) VALUES (:name, :service, :weeks)
				RETURNING id
				""").param("name", name).param("service", service).param("weeks", weeks).query(UUID.class).single();
	}

	private UUID groupEvent(UUID group, Instant startsAt, int capacity) {
		return jdbc.sql("""
				INSERT INTO schedule_event (kind, service_type_id, training_group_id, title, starts_at, ends_at,
				    capacity, visibility)
				VALUES ('CLASS', :service, :group, 'training-group-class', :startsAt, :endsAt, :capacity, 'PUBLIC')
				RETURNING id
				""").param("service", service).param("group", group).param("startsAt", utc(startsAt))
			.param("endsAt", utc(startsAt.plus(Duration.ofHours(1)))).param("capacity", capacity)
			.query(UUID.class).single();
	}

	private UUID series(UUID serviceType, UUID group) {
		return jdbc.sql("""
				INSERT INTO recurrence_series (service_type_id, training_group_id, title, weekday, local_start_time,
				    duration_minutes, starts_on, capacity, status)
				VALUES (:service, :group, 'training-group-series', 2, '18:00', 60, :startsOn, 10, 'ACTIVE') RETURNING id
				""").param("service", serviceType).param("group", group).param("startsOn", today().minusWeeks(2))
			.query(UUID.class).single();
	}

	private UUID seriesEvent(UUID series, Instant startsAt) {
		return jdbc.sql("""
				INSERT INTO schedule_event (kind, service_type_id, series_id, series_original_start, title, starts_at,
				    ends_at, capacity, visibility, status)
				VALUES ('CLASS', :service, :series, :startsAt, 'training-group-series', :startsAt, :endsAt, 10, 'PUBLIC',
				    :status)
				RETURNING id
				""").param("service", service).param("series", series).param("startsAt", utc(startsAt))
			.param("endsAt", utc(startsAt.plus(Duration.ofHours(1))))
			.param("status", startsAt.isBefore(now) ? "COMPLETED" : "SCHEDULED").query(UUID.class).single();
	}

	private void reserve(UUID event, UUID customer, String source) {
		jdbc.sql("""
				INSERT INTO reservation (event_id, customer_id, booked_by, source)
				VALUES (:event, :customer, :account, :source)
				""").param("event", event).param("customer", customer).param("account", admin).param("source", source)
			.update();
	}

	private List<String> activeSources(UUID customer) {
		return jdbc.sql("""
				SELECT event_id::text || ' ' || source FROM reservation WHERE customer_id = :customer AND status = 'ACTIVE'
				""").param("customer", customer).query(String.class).list();
	}

	private UUID eventGroup(UUID event) {
		return jdbc.sql("SELECT training_group_id FROM schedule_event WHERE id = :id").param("id", event)
			.query(UUID.class).optional().orElse(null);
	}

	private UUID pass(UUID customer, int entries) {
		return jdbc.sql("""
				INSERT INTO customer_pass (customer_id, variant_id, product_name, entries_total,
				entries_remaining, price_paid, status, valid_from, valid_until)
				VALUES (:customer, :variant, 'training-group-pass', :entries, :entries, 120, 'ACTIVE', :from, :until)
				RETURNING id
				""").param("customer", customer).param("variant", variant).param("entries", entries)
			.param("from", today()).param("until", today().plusDays(59)).query(UUID.class).single();
	}

	private int balance(UUID pass) {
		return jdbc.sql("SELECT entries_remaining FROM customer_pass WHERE id = :id").param("id", pass)
			.query(Integer.class).single();
	}

	private UUID service(String name, String category) {
		return jdbc.sql("""
				INSERT INTO service_type (name, category, default_duration_minutes, max_participants)
				VALUES (:name, :category, 60, 12) RETURNING id
				""").param("name", name).param("category", category).query(UUID.class).single();
	}

	private UUID customer(UUID account, String firstName, String lastName) {
		return jdbc.sql("""
				INSERT INTO customer_profile (kind, first_name, last_name, birth_date, account_id)
				VALUES ('ADULT', :firstName, :lastName, :birthDate, :account) RETURNING id
				""").param("firstName", firstName).param("lastName", LAST_NAME + lastName)
			.param("birthDate", LocalDate.now().minusYears(30)).param("account", account).query(UUID.class).single();
	}

	private UUID account(String name, String role, String token) {
		UUID id = jdbc.sql("INSERT INTO account (email, status) VALUES (:email, 'ACTIVE') RETURNING id")
			.param("email", name + EMAIL_DOMAIN).query(UUID.class).single();
		String uid = "training-group-" + id;
		jdbc.sql("INSERT INTO identity_link (account_id, provider, external_uid) VALUES (:id, 'FIREBASE', :uid)")
			.param("id", id).param("uid", uid).update();
		jdbc.sql("INSERT INTO account_role (account_id, role_id) SELECT :id, id FROM role WHERE code = :role")
			.param("id", id).param("role", role).update();
		if (token != null) {
			given(jwtDecoder.decode(token))
				.willReturn(Jwt.withTokenValue(token).header("alg", "RS256").subject(uid).build());
		}
		return id;
	}

	private ResultActions perform(MockHttpServletRequestBuilder request, String token) throws Exception {
		return mvc.perform(request.header("Authorization", "Bearer " + token));
	}

	private static LocalDate today() {
		return LocalDate.now(ZONE);
	}

	private static OffsetDateTime utc(Instant instant) {
		return OffsetDateTime.ofInstant(instant, ZoneOffset.UTC);
	}

}
