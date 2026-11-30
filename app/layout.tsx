import type { Metadata } from 'next';
import './globals.css';
export const metadata: Metadata = { title: 'dashboard_tools | Painel corporativo', description:'Fundação visual do dashboard_tools' };
// The editor is standalone and doesn't mount AppShell (which normally reads
// dashboard-theme). Restore this existing browser preference before the page
// paints, on every full navigation. No server-side state or account storage.
const restoreThemeBeforePaint = `try {
  document.documentElement.dataset.theme =
    window.localStorage.getItem('dashboard-theme') === 'dark' ? 'dark' : 'light';
} catch {
  document.documentElement.dataset.theme = 'light';
}`;

export default function RootLayout({children}:{children:React.ReactNode}) {
 return <html lang="pt-BR" suppressHydrationWarning>
  <head><script id="restore-dashboard-theme"
   dangerouslySetInnerHTML={{__html: restoreThemeBeforePaint}} /></head>
  <body>{children}</body>
 </html>;
}
