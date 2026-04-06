import type { UserPublic } from "@/client";

export const canListUsers = (user: UserPublic) =>
  user.role === "admin" || user.role === "manager";

export const canCreateUser = (user: UserPublic) => user.role === "admin";

export const canViewMetrics = (user: UserPublic) =>
  user.role === "admin" || user.role === "manager";

export const canUpdateAnyProfile = (user: UserPublic) => user.role === "admin";

export const canDeleteUser = (user: UserPublic) => user.role === "admin";
