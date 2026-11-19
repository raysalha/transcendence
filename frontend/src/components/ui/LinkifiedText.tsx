import { Fragment } from "react";
import { cn } from "../../lib/cn";

const URL_PATTERN = /(https?:\/\/[^\s<>"']+)/gi;
const URL_WITH_TRAILING_PUNCTUATION = /^(https?:\/\/[^\s<>"']+?)([.,;:!?]*)$/i;

type LinkifiedTextProps = {
  text: string;
  className?: string;
};

export default function LinkifiedText({ text, className }: LinkifiedTextProps) {
  return (
    <>
      {text.split(URL_PATTERN).map((part, index) => {
        const match = part.match(URL_WITH_TRAILING_PUNCTUATION);

        if (!match) {
          return <Fragment key={index}>{part}</Fragment>;
        }

        const url = match[1];
        const trailing = match[2];

        return (
          <Fragment key={index}>
            <a
              href={url}
              target="_blank"
              rel="noopener noreferrer"
              className={cn("underline decoration-current/40 underline-offset-2 hover:decoration-current", className)}
            >
              {url}
            </a>
            {trailing}
          </Fragment>
        );
      })}
    </>
  );
}
