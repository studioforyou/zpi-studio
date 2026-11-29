package studioforyou.pl.backend.trainings.internal;

import java.util.UUID;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.jspecify.annotations.Nullable;

import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import studioforyou.pl.backend.shared.api.AccountAuthentication;
import studioforyou.pl.backend.shared.api.ApiProblem;
import studioforyou.pl.backend.shared.api.ListResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupAutoCancellation.ChangeGroupAutoCancellationRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupAutoCancellation.GroupAutoCancellationResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.AddMemberRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.ChangeMemberRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.ChangeStatusRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.CreateGroupRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.MemberResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.SeriesResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.SettingsRequest;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.SettingsResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.TrainingGroupResponse;
import studioforyou.pl.backend.trainings.internal.TrainingGroupDtos.UpdateGroupRequest;

/**
 * Fixed training groups for administrators (#109): the groups, their members and the series whose
 * occurrences are the group's classes, the studio's default booking horizon, and the automatic
 * cancellation of the group's classes (#136). Members are booked on the group's classes by booking.
 */
@RestController
@PreAuthorize("hasRole('ADMIN')")
@RequestMapping("/api/v1/training-groups")
@Tag(name = "trainings")
class TrainingGroupController {

	private static final String PROBLEM = "application/problem+json";

	private final TrainingGroupManagement groups;

	private final TrainingGroupAutoCancellation autoCancellation;

	TrainingGroupController(TrainingGroupManagement groups, TrainingGroupAutoCancellation autoCancellation) {
		this.groups = groups;
		this.autoCancellation = autoCancellation;
	}

	@GetMapping
	@Operation(summary = "List training groups", operationId = "listTrainingGroups")
	ListResponse<TrainingGroupResponse> listTrainingGroups(
			@Parameter(description = "Only active (true) or inactive (false) groups; all when missing.")
			@RequestParam(required = false) @Nullable Boolean isActive) {
		return new ListResponse<>(this.groups.list(isActive));
	}

	@PostMapping
	@ResponseStatus(HttpStatus.CREATED)
	@Operation(summary = "Create a training group", operationId = "createTrainingGroup",
			description = "The kind of classes must be active and not personal training; it cannot be changed later.")
	@ApiResponse(responseCode = "201", description = "The created group.")
	@ApiResponse(responseCode = "400", description = "VALIDATION_FAILED, e.g. an inactive kind of classes or personal "
			+ "training.", content = @Content(mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "409", description = "TRAINING_GROUP_NAME_ALREADY_USED by another active group.",
			content = @Content(mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	TrainingGroupResponse createTrainingGroup(@Valid @RequestBody CreateGroupRequest request,
			AccountAuthentication authentication) {
		return this.groups.create(authentication.requireActiveAccountId(), request);
	}

	@GetMapping("/settings")
	@Operation(summary = "Get the studio-wide settings of training groups", operationId = "getTrainingGroupSettings")
	SettingsResponse getTrainingGroupSettings() {
		return new SettingsResponse(this.groups.defaultAutoBookWeeks());
	}

	@PutMapping("/settings")
	@Operation(summary = "Change the studio-wide settings of training groups", operationId = "changeTrainingGroupSettings",
			description = "Members of groups without their own horizon are booked this many weeks ahead from now on.")
	@ApiResponse(responseCode = "400", description = "VALIDATION_FAILED when autoBookWeeks is missing or not 1 to 12.",
			content = @Content(mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	SettingsResponse changeTrainingGroupSettings(@Valid @RequestBody SettingsRequest request,
			AccountAuthentication authentication) {
		return new SettingsResponse(
				this.groups.changeDefaultAutoBookWeeks(authentication.requireActiveAccountId(), request.autoBookWeeks()));
	}

	@GetMapping("/{groupId}")
	@Operation(summary = "Get a training group", operationId = "getTrainingGroup")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	TrainingGroupResponse getTrainingGroup(@PathVariable UUID groupId) {
		return this.groups.get(groupId);
	}

	@PutMapping("/{groupId}")
	@Operation(summary = "Change a training group's name and booking horizon", operationId = "updateTrainingGroup")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "409", description = "TRAINING_GROUP_NAME_ALREADY_USED by another active group.",
			content = @Content(mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	TrainingGroupResponse updateTrainingGroup(@PathVariable UUID groupId, @Valid @RequestBody UpdateGroupRequest request,
			AccountAuthentication authentication) {
		return this.groups.update(authentication.requireActiveAccountId(), groupId, request);
	}

	@PutMapping("/{groupId}/status")
	@Operation(summary = "Deactivate or reactivate a training group", operationId = "changeTrainingGroupStatus",
			description = "An inactive group's members are not booked automatically and it takes no new members or "
					+ "series; its members, series and reservations stay. Repeating it changes nothing.")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "409", description = "TRAINING_GROUP_NAME_ALREADY_USED: reactivating would give two "
			+ "active groups the same name.", content = @Content(mediaType = PROBLEM,
					schema = @Schema(implementation = ApiProblem.class)))
	TrainingGroupResponse changeTrainingGroupStatus(@PathVariable UUID groupId,
			@Valid @RequestBody ChangeStatusRequest request, AccountAuthentication authentication) {
		return this.groups.changeStatus(authentication.requireActiveAccountId(), groupId, request.isActive());
	}

	@GetMapping("/{groupId}/members")
	@Operation(summary = "List the members of a training group", operationId = "listTrainingGroupMembers",
			description = "Current members and people who join later, by last and first name.")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	ListResponse<MemberResponse> listTrainingGroupMembers(@PathVariable UUID groupId,
			@Parameter(description = "Also former members.") @RequestParam(defaultValue = "false") boolean includeFormer) {
		return new ListResponse<>(this.groups.members(groupId, includeFormer));
	}

	@PostMapping("/{groupId}/members")
	@ResponseStatus(HttpStatus.CREATED)
	@Operation(summary = "Add a participant to a training group", operationId = "addTrainingGroupMember",
			description = "With autoBook the participant is booked on the group's classes within the horizon right "
					+ "away, on their eligible pass; classes they cannot be booked on are reported by the group's "
					+ "automatic booking.")
	@ApiResponse(responseCode = "201", description = "The new membership.")
	@ApiResponse(responseCode = "404", description = "No such group or participant.", content = @Content(
			mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "409", description = "ALREADY_GROUP_MEMBER.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "422", description = "TRAINING_GROUP_INACTIVE or CUSTOMER_NOT_ACTIVE.", content = @Content(
			mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	MemberResponse addTrainingGroupMember(@PathVariable UUID groupId, @Valid @RequestBody AddMemberRequest request,
			AccountAuthentication authentication) {
		return this.groups.addMember(authentication.requireActiveAccountId(), groupId, request);
	}

	@PutMapping("/{groupId}/members/{membershipId}")
	@Operation(summary = "Switch a member's automatic booking on or off", operationId = "changeTrainingGroupMember",
			description = "Switching it off keeps the member's existing reservations.")
	@ApiResponse(responseCode = "404", description = "No such group or current membership.", content = @Content(
			mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	MemberResponse changeTrainingGroupMember(@PathVariable UUID groupId, @PathVariable UUID membershipId,
			@Valid @RequestBody ChangeMemberRequest request, AccountAuthentication authentication) {
		return this.groups.changeMember(authentication.requireActiveAccountId(), groupId, membershipId,
				request.autoBook());
	}

	@DeleteMapping("/{groupId}/members/{membershipId}")
	@Operation(summary = "Remove a member from a training group", operationId = "removeTrainingGroupMember",
			description = "Ends the membership today; it stays in the group's history. The member's automatic "
					+ "bookings of the group's classes that have not started are cancelled with the pass entry "
					+ "returned; places they booked themselves stay.")
	@ApiResponse(responseCode = "200", description = "The ended membership.")
	@ApiResponse(responseCode = "404", description = "No such group or current membership.", content = @Content(
			mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	MemberResponse removeTrainingGroupMember(@PathVariable UUID groupId, @PathVariable UUID membershipId,
			AccountAuthentication authentication) {
		return this.groups.removeMember(authentication.requireActiveAccountId(), groupId, membershipId);
	}

	@GetMapping("/{groupId}/series")
	@Operation(summary = "List the series of a training group", operationId = "listTrainingGroupSeries",
			description = "Recurring series whose occurrences are the group's classes, by weekday and time.")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	ListResponse<SeriesResponse> listTrainingGroupSeries(@PathVariable UUID groupId) {
		return new ListResponse<>(this.groups.series(groupId));
	}

	@GetMapping("/{groupId}/series/candidates")
	@Operation(summary = "List the series a training group can take", operationId = "listTrainingGroupSeriesCandidates",
			description = "Running series of the group's kind of classes. Those of another group carry its id and "
					+ "name and cannot be linked until they are unlinked there.")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	ListResponse<SeriesResponse> listTrainingGroupSeriesCandidates(@PathVariable UUID groupId) {
		return new ListResponse<>(this.groups.seriesCandidates(groupId));
	}

	@PutMapping("/{groupId}/series/{seriesId}")
	@Operation(summary = "Link a series to a training group", operationId = "linkTrainingGroupSeries",
			description = "The series' occurrences that have not started become classes of the group and its members "
					+ "are booked on them. Repeating it changes nothing.")
	@ApiResponse(responseCode = "404", description = "No such group or series.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "409", description = "SERIES_IN_OTHER_GROUP.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "422", description = "TRAINING_GROUP_INACTIVE, SERIES_SERVICE_MISMATCH or SERIES_ENDED.",
			content = @Content(mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	SeriesResponse linkTrainingGroupSeries(@PathVariable UUID groupId, @PathVariable UUID seriesId,
			AccountAuthentication authentication) {
		return this.groups.linkSeries(authentication.requireActiveAccountId(), groupId, seriesId);
	}

	@DeleteMapping("/{groupId}/series/{seriesId}")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	@Operation(summary = "Unlink a series from a training group", operationId = "unlinkTrainingGroupSeries",
			description = "The series' occurrences that have not started are no longer classes of the group. "
					+ "Reservations on them stay.")
	@ApiResponse(responseCode = "204", description = "Unlinked.")
	@ApiResponse(responseCode = "404", description = "No such group, or the series is not linked to it.",
			content = @Content(mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	void unlinkTrainingGroupSeries(@PathVariable UUID groupId, @PathVariable UUID seriesId,
			AccountAuthentication authentication) {
		this.groups.unlinkSeries(authentication.requireActiveAccountId(), groupId, seriesId);
	}

	@GetMapping("/{groupId}/auto-cancellation")
	@Operation(summary = "Get the automatic cancellation of a group's classes",
			operationId = "getTrainingGroupAutoCancellation",
			description = "Whether the rule cancelling classes with too few participants is switched off for every "
					+ "class of the group.")
	@ApiResponse(responseCode = "200", description = "The group's automatic cancellation.")
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	GroupAutoCancellationResponse getAutoCancellation(@PathVariable UUID groupId) {
		return this.autoCancellation.get(groupId);
	}

	@PutMapping("/{groupId}/auto-cancellation")
	@Operation(summary = "Switch the automatic cancellation of a group's classes off",
			operationId = "changeTrainingGroupAutoCancellation",
			description = "disabled true keeps every class of the group, also later ones, from being cancelled "
					+ "automatically for too few participants; false makes them follow the rule of their service "
					+ "again. The group's other booking rules stay; the change creates a new version of the group's "
					+ "booking policy. Classes already cancelled automatically stay cancelled. Repeating it changes "
					+ "nothing.")
	@ApiResponse(responseCode = "200", description = "The group's automatic cancellation after the change.")
	@ApiResponse(responseCode = "400", description = "VALIDATION_FAILED when disabled is missing.", content = @Content(
			mediaType = PROBLEM, schema = @Schema(implementation = ApiProblem.class)))
	@ApiResponse(responseCode = "404", description = "No such group.", content = @Content(mediaType = PROBLEM,
			schema = @Schema(implementation = ApiProblem.class)))
	GroupAutoCancellationResponse changeAutoCancellation(@PathVariable UUID groupId,
			@Valid @RequestBody ChangeGroupAutoCancellationRequest request, AccountAuthentication authentication) {
		return this.autoCancellation.change(authentication.requireActiveAccountId(), groupId, request.disabled());
	}

}
