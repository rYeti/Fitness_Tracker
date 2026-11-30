import { createContext, useContext } from 'react';
import type { Lang } from './types';

/** The video's language, for anything that formats a number on screen (1,6 in German, 1.6 in English). */
export const LangContext = createContext<Lang>('de');
export const useNumber = () => {
  const lang = useContext(LangContext);
  return (n: number, decimals = 0) => new Intl.NumberFormat(lang === 'de' ? 'de-DE' : 'en-GB', { minimumFractionDigits: decimals, maximumFractionDigits: decimals }).format(n);
};
