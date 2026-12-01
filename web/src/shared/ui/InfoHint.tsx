import type { ReactNode } from 'react';
import { Button, Popover, Text } from '@mantine/core';
import { IconInfoCircle } from '@tabler/icons-react';

/** A small button that shows an explanation on demand instead of a paragraph on the page. */
export function InfoHint({ label, children }: { label: string; children: ReactNode }) {
  return (
    <Popover width={360} position="bottom-end" withArrow shadow="md">
      <Popover.Target>
        <Button
          variant="subtle"
          color="gray"
          size="compact-sm"
          leftSection={<IconInfoCircle size={16} />}
        >
          {label}
        </Button>
      </Popover.Target>
      <Popover.Dropdown>
        <Text size="sm">{children}</Text>
      </Popover.Dropdown>
    </Popover>
  );
}
