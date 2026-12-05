package studioforyou.pl.backend.booking.internal;

import java.util.UUID;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;

import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import studioforyou.pl.backend.shared.api.ApiProblem;
import studioforyou.pl.backend.shared.api.ListResponse;

/**
 * Administrators see whether the members of fixed groups are booked on the groups' classes (#109).
 */
@RestController
@PreAuthorize("hasRole('ADMIN')")
@RequestMapping("/api/v1/training-groups")
@Tag(name = "booking")
class GroupAutoBookingController {

	private final GroupAutoBookingService autoBooking;

	GroupAutoBookingController(GroupAutoBookingService autoBooking) {
		this.autoBooking = autoBooking;
	}

	@GetMapping("/auto-booking")
	@Operation(summary = "Summarize the automatic booking of active training groups",
			operationId = "listTrainingGroupAutoBookingSummaries")
	@Transactional(readOnly = true)
	ListResponse<GroupBookingOverview.Summary> listTrainingGroupAutoBookingSummaries() {
		return new ListResponse<>(this.autoBooking.summaries());
	}

	@GetMapping("/{groupId}/auto-booking")
	@Operation(summary = "Get the automatic booking of a training group", operationId = "getTrainingGroupAutoBooking",
			description = "Each current and future member on each class of the group within its horizon, with the "
					+ "reason a member who should be booked is not.")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(
			mediaType = "application/problem+json", schema = @Schema(implementation = ApiProblem.class)))
	@Transactional(readOnly = true)
	GroupBookingOverview getTrainingGroupAutoBooking(@PathVariable UUID groupId) {
		return this.autoBooking.overview(groupId);
	}

}
