import type { ReactNode } from 'react';
import { Group, Title } from '@mantine/core';

type PageHeaderProps = {
  title: ReactNode;
  /** Buttons on the right, e.g. the page's main action. */
  actions?: ReactNode;
  /** Badges or other details next to the title. */
  aside?: ReactNode;
};

/** The heading of a page: its title and, on the right, its actions. */
export function PageHeader({ title, actions, aside }: PageHeaderProps) {
  return (
    <Group justify="space-between" align="center" gap="md" mb="lg" wrap="wrap">
      <Group gap="sm" align="center">
        <Title order={1}>{title}</Title>
        {aside}
      </Group>
      {actions && <Group gap="sm">{actions}</Group>}
    </Group>
  );
}
