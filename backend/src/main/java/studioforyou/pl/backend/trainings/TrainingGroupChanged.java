package studioforyou.pl.backend.trainings;

import java.util.UUID;

import org.jspecify.annotations.Nullable;

/**
 * Something deciding which classes the members of a fixed group are booked on changed: a series
 * was linked to the group, its booking horizon changed or it became active again. Published inside
 * the transaction of the change; {@code groupId} is {@code null} when the studio's default horizon
 * changed, which concerns every group.
 */
public record TrainingGroupChanged(@Nullable UUID groupId, UUID actorId) {
}
