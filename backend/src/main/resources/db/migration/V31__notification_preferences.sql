-- V31
--
-- Notification preferences of clients and trainers (communication; #147)
-- In the app's Profile a person decides, per notification type and separately for each role, whether
-- it reaches the phone screen (PUSH) and whether it is kept in the app's inbox (IN_APP). With both
-- switched off nothing is created. No row means the channel is on.
-- Push was the only channel so far, so preferences of other channels have no meaning and go away.
-- A notification kept from the inbox still exists for its push and for the studio's send history.

DELETE FROM notification_preference WHERE channel NOT IN ('PUSH', 'IN_APP');

ALTER TABLE notification_preference ADD COLUMN recipient_role VARCHAR(10);
UPDATE notification_preference SET recipient_role = 'CLIENT';
ALTER TABLE notification_preference ALTER COLUMN recipient_role SET NOT NULL;

ALTER TABLE notification_preference DROP CONSTRAINT notification_preference_pkey;
ALTER TABLE notification_preference
    ADD PRIMARY KEY (account_id, recipient_role, notification_type_id, channel),
    ADD CONSTRAINT ck_notification_preference_channel CHECK (channel IN ('PUSH', 'IN_APP')),
    ADD CONSTRAINT ck_notification_preference_role CHECK (recipient_role IN ('CLIENT', 'TRAINER', 'ADMIN'));

COMMENT ON TABLE notification_preference IS '[communication] A person''s choice, per role and notification type, whether a channel is used: PUSH (the phone screen) or IN_APP (the inbox). Marketing consents are in documents.';
COMMENT ON COLUMN notification_preference.recipient_role IS 'The role the notifications concern (CLIENT, TRAINER), as notification.recipient_role.';
COMMENT ON COLUMN notification_preference.channel IS 'PUSH: shown on the phone screen. IN_APP: kept in the app''s inbox.';
COMMENT ON COLUMN notification_preference.enabled IS 'FALSE: the person switched the channel off. No row, or TRUE: the channel is used.';

ALTER TABLE notification ADD COLUMN in_app BOOLEAN NOT NULL DEFAULT TRUE;
COMMENT ON COLUMN notification.in_app IS 'Whether the notification is in the recipient''s inbox. FALSE when they switched the inbox off for its type: it is only pushed.';
