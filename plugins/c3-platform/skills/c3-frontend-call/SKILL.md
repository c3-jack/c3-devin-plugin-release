---
name: c3-frontend-call
description: Use when a React page or component calls a C3 backend method through c3Action.
---
Check react/src/components/ for an existing component to copy before writing a new one. Call the backend with c3Action (returns the backend value directly), use Kendo components and Tailwind classes, add the entity interface to react/src/Interfaces.tsx and the route in App.tsx.

```tsx
import { useState } from 'react';
import { Button } from '@progress/kendo-react-buttons';
import { c3Action } from '@/c3Action';
import { Book } from '@/Interfaces';

export default function BookLookup() {
  const [book, setBook] = useState<Book | null>(null);

  async function loadBook(bookId: string) {
    setBook(await c3Action('Library.Book', 'getBookWithLoans', [bookId]));
  }

  return (
    <div className="p-4">
      <Button onClick={() => loadBook('book_1')}>Load book</Button>
      {book && <div className="mt-4">{book.title}: {book.loans?.length ?? 0} loans</div>}
    </div>
  );
}
```
