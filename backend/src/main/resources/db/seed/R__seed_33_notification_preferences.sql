-- Seed 33: notification preferences of clients and trainers (#147), DEV/STAGE only.
-- Katarzyna Zielińska gets no push about classes opening for booking (still in her inbox).
-- Karolina Szymańska, trainer and client, gets no push about new messages as a client, and offers of
-- substitutions as a trainer only as a push, without an inbox entry.
-- Insert-only: changes made in the app are kept.
INSERT INTO notification_preference (account_id, recipient_role, notification_type_id, channel, enabled) VALUES
    ('03000000-0000-0000-0000-000000000004', 'CLIENT',  15, 'PUSH',   FALSE),
    ('03000000-0000-0000-0000-000000000011', 'CLIENT',   4, 'PUSH',   FALSE),
    ('03000000-0000-0000-0000-000000000011', 'TRAINER', 13, 'IN_APP', FALSE)
ON CONFLICT DO NOTHING;
