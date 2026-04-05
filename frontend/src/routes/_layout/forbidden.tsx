import { createFileRoute, Link } from "@tanstack/react-router"
import { ShieldX } from "lucide-react"

import { Button } from "@/components/ui/button"

export const Route = createFileRoute("/_layout/forbidden")({
  component: Forbidden,
  head: () => ({
    meta: [{ title: "Access Denied - FastAPI Template" }],
  }),
})

function Forbidden() {
  return (
    <div className="flex flex-col items-center justify-center gap-6 py-24">
      <ShieldX className="size-16 text-muted-foreground" />
      <div className="text-center">
        <h1 className="text-2xl font-bold tracking-tight">Access Denied</h1>
        <p className="mt-2 text-muted-foreground">
          You don't have permission to access this page.
        </p>
      </div>
      <Button asChild>
        <Link to="/">Go to Dashboard</Link>
      </Button>
    </div>
  )
}
