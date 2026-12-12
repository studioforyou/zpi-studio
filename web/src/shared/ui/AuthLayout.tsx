import type { ReactNode } from 'react';
import { Box, Center, Stack, Text } from '@mantine/core';
import { pl } from '@/shared/i18n/pl';
import classes from './AuthLayout.module.css';
import { Logo } from './Logo';

/** Public pages of the panel: the studio logo on the left, the form on the right. */
export function AuthLayout({ children }: { children: ReactNode }) {
  return (
    <div className={classes.layout}>
      <Center className={classes.brand}>
        <Stack align="center" gap="lg">
          <Logo size={260} title={pl.appName} />
          <Text fw={700} size="xl" c="var(--app-highlight)">
            {pl.panelName}
          </Text>
        </Stack>
      </Center>
      <Center className={classes.form}>
        <Box w="100%" maw={380}>
          {children}
        </Box>
      </Center>
    </div>
  );
}
