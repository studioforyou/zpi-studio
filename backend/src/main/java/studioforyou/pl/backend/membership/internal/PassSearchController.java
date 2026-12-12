package studioforyou.pl.backend.membership.internal;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;

import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import studioforyou.pl.backend.configuration.StudioSettings;
import studioforyou.pl.backend.shared.api.PageResponse;

/**
 * Passes of all participants, or of those matching a search, for administrators.
 */
@RestController
@RequestMapping("/api/v1/customer-passes")
@Tag(name = "membership")
@PreAuthorize("hasRole('ADMIN')")
public class PassSearchController {

	private final CustomerPassService passes;

	private final StudioSettings studio;

	public PassSearchController(CustomerPassService passes, StudioSettings studio) {
		this.passes = passes;
		this.studio = studio;
	}

	@GetMapping
	@ApiResponse(responseCode = "200", description = "The passes, all or the matching ones.")
	@Operation(summary = "List or search participants' passes", operationId = "searchCustomerPasses",
			description = "Without a query: every pass of the studio, newest first. With a query: passes of the active "
					+ "participants whose name, phone number or e-mail address contains it (a child also matches its "
					+ "guardian's address), by participant in name order and newest first; at most "
					+ CustomerPassService.MAX_SEARCHED_PARTICIPANTS + " participants are searched. Each pass comes "
					+ "with its holder's name and e-mail address, so participants with the same name can be told "
					+ "apart.")
	public PageResponse<HeldPassResponse> search(
			@Parameter(description = "Part of the first and/or last name, the phone number or the e-mail address; "
					+ "blank or left out lists every pass.")
			@RequestParam(defaultValue = "") String query,
			@RequestParam(defaultValue = "0") @Min(0) int page,
			@RequestParam(defaultValue = "20") @Min(1) @Max(100) int size) {
		PageResponse<CustomerPassService.HeldPass> found = query.isBlank() ? passes.listAll(page, size)
				: passes.search(query, page, size);
		Map<UUID, List<PassSuspension>> suspensions = passes
			.suspensionsOf(found.items().stream().map(CustomerPassService.HeldPass::pass).toList());
		String currency = studio.currency();
		return found.map((held) -> new HeldPassResponse(PassHolderResponse.from(held.holder()),
				CustomerPassResponse.from(held.pass(), currency,
						suspensions.getOrDefault(held.pass().getId(), List.of()), studio.today())));
	}

}
