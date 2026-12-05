import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, expect, test } from 'vitest';
import { ColorSchemeToggle } from '@/app/layout/ColorSchemeToggle';
import { renderWithProviders } from './renderWithProviders';

afterEach(() => window.localStorage.clear());

test('switches the panel to the dark scheme and back, and remembers the choice', async () => {
  renderWithProviders(<ColorSchemeToggle />);
  const root = document.documentElement;
  expect(root).toHaveAttribute('data-mantine-color-scheme', 'light');

  await userEvent.click(screen.getByRole('button', { name: 'Ciemny motyw' }));

  expect(root).toHaveAttribute('data-mantine-color-scheme', 'dark');
  expect(window.localStorage.getItem('mantine-color-scheme-value')).toBe('dark');

  await userEvent.click(screen.getByRole('button', { name: 'Jasny motyw' }));

  expect(root).toHaveAttribute('data-mantine-color-scheme', 'light');
});
