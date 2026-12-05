package studioforyou.pl.backend.configuration;

import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.Optional;
import java.util.UUID;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Studio-wide settings for business modules: the studio's time zone, today's date in it,
 * the studio's currency and how far ahead fixed groups are booked. While no studio row exists, the
 * {@code studio} column defaults apply.
 */
@Component
public class StudioSettings {

	static final ZoneId DEFAULT_ZONE = ZoneId.of("Europe/Warsaw");

	static final String DEFAULT_CURRENCY = "PLN";

	/** Weeks ahead fixed groups are booked while no studio row exists, as the column default. */
	static final int DEFAULT_GROUP_AUTO_BOOK_WEEKS = 4;

	private final StudioRepository studios;

	private final JdbcClient jdbc;

	private final Clock clock = Clock.systemUTC();

	public StudioSettings(StudioRepository studios, JdbcClient jdbc) {
		this.studios = studios;
		this.jdbc = jdbc;
	}

	public ZoneId zone() {
		return studios.findFirstBy().map((studio) -> ZoneId.of(studio.getTimeZone())).orElse(DEFAULT_ZONE);
	}

	public LocalDate today() {
		return LocalDate.now(clock.withZone(zone()));
	}

	/** The ISO 4217 code of the currency prices are kept in. */
	public String currency() {
		return studios.findFirstBy().map(Studio::getCurrency).orElse(DEFAULT_CURRENCY);
	}

	public String name() {
		return studios.findFirstBy().map(Studio::getName).orElse("Studio");
	}

	/** Time to report a discrepancy after the trainer confirms a personal session. */
	public int personalTrainingDisputeHours() {
		return studios.findFirstBy().map(Studio::getPersonalTrainingDisputeHours).orElse(24);
	}

	public boolean substitutionNeedsApproval() {
		return studios.findFirstBy().map(Studio::isSubstitutionNeedsApproval).orElse(true);
	}

	/** How many weeks ahead the members of fixed groups are booked, unless their group sets its own. */
	public int groupAutoBookWeeks() {
		return this.jdbc.sql("SELECT group_auto_book_weeks FROM studio ORDER BY id LIMIT 1")
			.query(Integer.class)
			.optional()
			.orElse(DEFAULT_GROUP_AUTO_BOOK_WEEKS);
	}

	/**
	 * Changes how many weeks ahead fixed groups are booked by default; the caller validates the
	 * value and records the change. Without a studio row nothing is stored.
	 *
	 * @return the id of the changed studio, empty without a studio row
	 */
	@Transactional(propagation = Propagation.MANDATORY)
	public Optional<UUID> changeGroupAutoBookWeeks(int weeks) {
		return this.jdbc.sql("UPDATE studio SET group_auto_book_weeks = :weeks, updated_at = now() "
				+ "WHERE id = (SELECT id FROM studio ORDER BY id LIMIT 1) RETURNING id")
			.param("weeks", weeks)
			.query(UUID.class)
			.optional();
	}

}
