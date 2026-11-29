package studioforyou.pl.backend.trainings.internal;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.jspecify.annotations.Nullable;

import studioforyou.pl.backend.customer.CustomerKind;

/**
 * Requests and responses of managing fixed groups.
 */
final class TrainingGroupDtos {

	static final int MAX_NAME_LENGTH = 120;

	static final int MIN_WEEKS = 1;

	static final int MAX_WEEKS = 12;

	private static final String WEEKS = "How many weeks ahead the members are booked automatically, 1 to 12.";

	private TrainingGroupDtos() {
	}

	@Schema(name = "TrainingGroup", description = "A fixed group of participants, e.g. \"Pole dance beginners Tue/Thu\".")
	record TrainingGroupResponse(UUID id, @Schema(example = "Pole dance początkujący wt/czw 18:00") String name,
			UUID serviceTypeId, boolean isActive,
			@Schema(description = "The group's own booking horizon in weeks; null means the studio's.") @Nullable Integer autoBookWeeks,
			@Schema(description = "How many weeks ahead the members are booked: the group's own value or the studio's.")
			int effectiveAutoBookWeeks,
			@Schema(description = "People who are members today.") int memberCount,
			@Schema(description = "Weekly slots of the series linked to the group, by weekday and time.")
			List<GroupSlotResponse> slots, Instant createdAt) {
	}

	@Schema(name = "TrainingGroupSlot", description = "A weekly slot of a series linked to the group.")
	record GroupSlotResponse(UUID seriesId, @Schema(description = "ISO weekday, 1 = Monday.", example = "2") int weekday,
			@Schema(type = "string", example = "18:00:00") LocalTime localStartTime, int durationMinutes) {
	}

	@Schema(name = "CreateTrainingGroupRequest")
	record CreateGroupRequest(@NotBlank @Size(max = MAX_NAME_LENGTH) String name, @NotNull UUID serviceTypeId,
			@Schema(description = WEEKS + " Missing or null: the studio's value.") @Min(MIN_WEEKS) @Max(MAX_WEEKS)
			@Nullable Integer autoBookWeeks) {
	}

	@Schema(name = "UpdateTrainingGroupRequest", description = "The kind of classes of a group cannot be changed.")
	record UpdateGroupRequest(@NotBlank @Size(max = MAX_NAME_LENGTH) String name,
			@Schema(description = WEEKS + " Null: the studio's value.") @Min(MIN_WEEKS) @Max(MAX_WEEKS)
			@Nullable Integer autoBookWeeks) {
	}

	@Schema(name = "ChangeTrainingGroupStatusRequest")
	record ChangeStatusRequest(@Schema(description = "false deactivates the group: its members are no longer booked "
			+ "automatically; true makes it active again.") @NotNull Boolean isActive) {
	}

	@Schema(name = "TrainingGroupMember", description = "A participant's membership in a fixed group.")
	record MemberResponse(UUID membershipId, UUID customerId, @Schema(example = "Ola") String firstName,
			@Schema(example = "Kowalska") String lastName, CustomerKind kind,
			@Schema(description = "Whether the participant's profile is active.") boolean customerActive,
			@Schema(description = "Whether the member is booked on the group's classes automatically.") boolean autoBook,
			@Schema(description = "First day of the membership.") LocalDate joinedOn,
			@Schema(description = "The day the membership ended; null for a current or future member.")
			@Nullable LocalDate leftOn) {
	}

	@Schema(name = "AddTrainingGroupMemberRequest")
	record AddMemberRequest(@NotNull UUID customerId,
			@Schema(description = "First day of the membership; today when missing. At most a year ahead.")
			@Nullable LocalDate joinedOn,
			@Schema(description = "Book the member on the group's classes automatically; true when missing.")
			@Nullable Boolean autoBook) {
	}

	@Schema(name = "ChangeTrainingGroupMemberRequest")
	record ChangeMemberRequest(@Schema(description = "Book the member on the group's classes automatically.")
			@NotNull Boolean autoBook) {
	}

	@Schema(name = "TrainingGroupSeries", description = "A recurring series whose occurrences are classes of a group.")
	record SeriesResponse(UUID seriesId, @Nullable String title,
			@Schema(description = "ISO weekday, 1 = Monday.", example = "2") int weekday,
			@Schema(type = "string", example = "18:00:00") LocalTime localStartTime, int durationMinutes,
			int intervalWeeks, LocalDate startsOn,
			@Schema(description = "Last day of the series; null without an end.") @Nullable LocalDate endsOn,
			@Schema(description = "ACTIVE or ENDED.") String status, @Nullable Integer capacity,
			@Nullable String roomName, @Nullable String staffName,
			@Schema(description = "The group the series belongs to, or null.") @Nullable UUID trainingGroupId,
			@Nullable String trainingGroupName) {
	}

	@Schema(name = "TrainingGroupSettings", description = "Studio-wide settings of fixed groups.")
	record SettingsResponse(@Schema(description = "How many weeks ahead members of groups without their own "
			+ "value are booked.", example = "4") int autoBookWeeks) {
	}

	@Schema(name = "ChangeTrainingGroupSettingsRequest")
	record SettingsRequest(@Schema(description = WEEKS) @NotNull @Min(MIN_WEEKS) @Max(MAX_WEEKS) Integer autoBookWeeks) {
	}

}
