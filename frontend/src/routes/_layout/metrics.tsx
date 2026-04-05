import { useSuspenseQuery } from "@tanstack/react-query"
import { createFileRoute, redirect } from "@tanstack/react-router"
import { BarChart3 } from "lucide-react"

import { UsersService, UtilsService } from "@/client"
import { canViewMetrics } from "@/utils/permissions"

export const Route = createFileRoute("/_layout/metrics")({
  component: Metrics,
  beforeLoad: async () => {
    try {
      const user = await UsersService.readUserMe()
      if (!canViewMetrics(user)) {
        throw redirect({ to: "/forbidden" })
      }
    } catch (e) {
      if (
        e instanceof Response ||
        (e as { _isRedirect?: boolean })?._isRedirect
      )
        throw e
      throw redirect({ to: "/forbidden" })
    }
  },
  head: () => ({
    meta: [{ title: "Metrics - FastAPI Template" }],
  }),
})

function MetricCard({ title, value }: { title: string; value: string }) {
  return (
    <div className="rounded-lg border p-6">
      <div className="flex items-center gap-2 text-muted-foreground">
        <BarChart3 className="size-4" />
        <span className="text-sm font-medium">{title}</span>
      </div>
      <p className="mt-2 text-3xl font-bold">{value}</p>
    </div>
  )
}

function Metrics() {
  const { data } = useSuspenseQuery({
    queryKey: ["metrics"],
    queryFn: () => UtilsService.getMetrics(),
  })

  const metrics = data as {
    total_users: number
    total_items: number
    users_by_role: Record<string, number>
  }

  return (
    <div className="flex flex-col gap-6">
      <div>
        <h1 className="text-2xl font-bold tracking-tight">Metrics</h1>
        <p className="text-muted-foreground">
          Overview of key application metrics
        </p>
      </div>
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        <MetricCard title="Total Users" value={String(metrics.total_users)} />
        <MetricCard title="Total Items" value={String(metrics.total_items)} />
        {Object.entries(metrics.users_by_role).map(([role, count]) => (
          <MetricCard
            key={role}
            title={`${role.charAt(0).toUpperCase() + role.slice(1)}s`}
            value={String(count)}
          />
        ))}
      </div>
    </div>
  )
}
