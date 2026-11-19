import { createServerClient } from '@supabase/ssr';
import { NextResponse, type NextRequest } from 'next/server';
import { isAdminEmail } from '@/lib/admin';

export async function proxy(request: NextRequest) {
  let supabaseResponse = NextResponse.next({ request });

  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() { return request.cookies.getAll(); },
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
          supabaseResponse = NextResponse.next({ request });
          cookiesToSet.forEach(({ name, value, options }) =>
            supabaseResponse.cookies.set(name, value, options),
          );
        },
      },
    },
  );

  const { data: { user } } = await supabase.auth.getUser();

  if (!user && request.nextUrl.pathname.startsWith('/planner')) {
    return NextResponse.redirect(new URL('/', request.url));
  }

  // /admin: server-side gate in front of the client redirect in app/admin/page.tsx.
  // Signed out goes to the login page, a signed-in non-admin goes to the planner.
  if (request.nextUrl.pathname === '/admin' || request.nextUrl.pathname.startsWith('/admin/')) {
    if (!user) return NextResponse.redirect(new URL('/', request.url));
    if (!isAdminEmail(user.email)) return NextResponse.redirect(new URL('/planner', request.url));
  }

  if (user && request.nextUrl.pathname === '/') {
    return NextResponse.redirect(new URL('/planner', request.url));
  }

  return supabaseResponse;
}

export const config = {
  matcher: ['/', '/planner/:path*', '/admin/:path*'],
};
