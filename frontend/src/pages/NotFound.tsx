import { PageContainer } from "../components/ui/Page";
import { EmptyState } from "../components/ui/States";
import { ButtonLink } from "../components/ui/Button";

export default function NotFound() {
  return (
    <PageContainer className="flex flex-1 items-center">
      <EmptyState
        className="w-full"
        icon="?"
        title="This page rolled off the board"
        description="The page you are looking for does not exist or may have moved."
        action={<ButtonLink to="/">Back to home</ButtonLink>}
      />
    </PageContainer>
  );
}
