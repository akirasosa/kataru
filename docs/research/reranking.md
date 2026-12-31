# Scoring search results

Search ranks articles by closeness of embeddings and by matching words. Workers AI's `clairic-flash` then scores the top five, and those with 0.5 or more are returned. This is why.

Measured on 2026-12-16 over 91 articles, with 50 queries that have an answer and 5 that have none (recipes, cats and so on). A line can be drawn when the lowest score of a hit is well above the highest score of a miss.

| Scored by | Recall@5 | MRR | Lowest hit | Highest miss |
| --- | --- | --- | --- | --- |
| Nothing (embeddings and words) | 0.99 | 0.98 | 0.624 | 0.618 |
| Vertex AI Ranking API default-005 | 0.99 | 0.99 | 0.264 | 0.345 |
| Vertex AI Ranking API fast-005 | 0.99 | 1.00 | 0.082 | 0.097 |
| Gemini Decision 2 | 0.99 | 0.98 | 0.807 | 0.040 |
| Workers AI `clef-flash` | 0.99 | 0.95 | 0.241 | 0.109 |
| **Workers AI `clairic-flash`** | 0.99 | 0.99 | 0.523 | 0.264 |

- All rank about equally well. They differ in whether a line can be drawn.
- Decision 2 separates best, but its free tier is too small for the app's search and it would cost about $2.40 a month. The free tier of `clairic-flash` covers about 130 searches a day.
- From the VM, `clairic-flash` usually takes 0.5 to 0.7 seconds for five in parallel. The first call has taken 7 to 27 seconds. It is a research preview and may stop.
- When it does not answer, the score without it is cut at 0.65.
- For a query of one word, such as "blood", it dropped even articles with the word in their title. So an article that has every word of the query is listed after the others, however low its score (2026-12-27).
