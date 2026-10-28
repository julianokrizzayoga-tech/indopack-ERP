/**
 * Firecrawl Service Integration for IndoPack Store
 * Provides web scraping, catalog extraction, and markdown parsing
 * Official Firecrawl SDK: https://github.com/firecrawl/firecrawl
 */
import FirecrawlApp from '@mendable/firecrawl-js';

const API_KEY = import.meta.env?.VITE_FIRECRAWL_API_KEY || "";

export const firecrawlApp = API_KEY ? new FirecrawlApp({ apiKey: API_KEY }) : null;

/**
 * Scrapes a single URL and returns markdown/html
 * @param {string} url - Target URL to scrape
 * @param {object} options - Firecrawl scraping options
 */
export async function scrapeWebsite(url, options = {}) {
  if (!firecrawlApp) {
    console.info(`[Firecrawl] SDK initialized in client mode. For cloud scraping, set VITE_FIRECRAWL_API_KEY in .env.`);
    return {
      success: false,
      message: "Firecrawl SDK ready. Set VITE_FIRECRAWL_API_KEY in .env to enable direct cloud crawling.",
      url
    };
  }

  try {
    const response = await firecrawlApp.scrapeUrl(url, {
      formats: ['markdown', 'html'],
      ...options
    });
    return { success: true, data: response };
  } catch (error) {
    console.error("[Firecrawl] Crawl error:", error);
    return { success: false, error: error.message };
  }
}

/**
 * Crawls a website recursively
 * @param {string} url - Base URL to start crawl
 */
export async function crawlWebsite(url, limit = 5) {
  if (!firecrawlApp) {
    return {
      success: false,
      message: "Firecrawl SDK ready. Set VITE_FIRECRAWL_API_KEY in .env for recursive crawling.",
      url
    };
  }

  try {
    const crawlResponse = await firecrawlApp.crawlUrl(url, {
      limit,
      scrapeOptions: { formats: ['markdown'] }
    });
    return { success: true, data: crawlResponse };
  } catch (error) {
    console.error("[Firecrawl] Recursive crawl error:", error);
    return { success: false, error: error.message };
  }
}
