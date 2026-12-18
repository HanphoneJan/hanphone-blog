'use client'

import { Suspense } from 'react'
import { useSearchParams } from 'next/navigation'
import AuthForm from '@/components/LoginForm'

function LoginFormWithParams() {
  const searchParams = useSearchParams()
  const next = searchParams.get('next')
  return <AuthForm mode="page" redirectTo={next ?? undefined} />
}

export default function LoginPage() {
  return (
    <Suspense fallback={<div className="min-h-screen bg-[rgb(var(--bg))]" />}>
      <LoginFormWithParams />
    </Suspense>
  )
}
