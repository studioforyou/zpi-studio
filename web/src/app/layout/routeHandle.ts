import type { UIMatch } from 'react-router';

export type Crumb = { label: string; to?: string };

/** What a route tells the layout: its place in the breadcrumbs. */
export type RouteHandle = { crumbs: Crumb[] };

export function crumbsOf(matches: UIMatch[]): Crumb[] {
  for (let index = matches.length - 1; index >= 0; index--) {
    const handle = matches[index].handle as RouteHandle | undefined;
    if (handle?.crumbs) {
      return handle.crumbs;
    }
  }
  return [];
}
