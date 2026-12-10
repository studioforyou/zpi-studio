import { createContext, useContext, useEffect } from 'react';

type PageCrumbSetter = (label: string | null) => void;

/** Set by the layout: lets a page name itself in the breadcrumbs, e.g. with a person's name. */
export const PageCrumbContext = createContext<PageCrumbSetter>(() => {});

/** Shows `label` as the last breadcrumb while the calling page is open. */
export function usePageCrumb(label: string | null | undefined) {
  const setLabel = useContext(PageCrumbContext);
  useEffect(() => {
    setLabel(label ?? null);
    return () => setLabel(null);
  }, [label, setLabel]);
}
