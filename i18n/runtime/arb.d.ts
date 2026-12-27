/** Bun imports ARB resources using its JSON loader, including in standalone builds. */
declare module "*.arb" {
  const catalog: Record<string, unknown>;
  export default catalog;
}
