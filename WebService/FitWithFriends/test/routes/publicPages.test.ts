import fs from 'fs';
import path from 'path';
import * as RequestUtilities from '../testUtilities/testRequestUtilities';

/*
    Tests the public web pages (homepage, support, privacy policy, join page).

    The May 2026 redesign rewrote main.css for the join page and dropped the
    classes the homepage used, so fitwithfriends.app rendered unstyled. The
    "every class is styled" tests catch that kind of drift: each class a page
    uses must be defined in main.css or in the page's own <style> block.
*/

const mainCss = fs.readFileSync(path.join(__dirname, '../../public/stylesheets/main.css'), 'utf8');

const BROWSER_UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

function classesUsedIn(html: string): string[] {
    const classes = new Set<string>();
    for (const match of html.matchAll(/class="([^"]+)"/g)) {
        for (const name of match[1].split(/\s+/)) {
            if (name) {
                classes.add(name);
            }
        }
    }
    return [...classes];
}

function inlineStylesIn(html: string): string {
    return [...html.matchAll(/<style>([\s\S]*?)<\/style>/g)].map(m => m[1]).join('\n');
}

function unstyledClasses(html: string): string[] {
    const css = mainCss + '\n' + inlineStylesIn(html);
    return classesUsedIn(html).filter(name => {
        const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        return !new RegExp('\\.' + escaped + '(?![\\w-])').test(css);
    });
}

test('Homepage renders with the App Store link and footer links', async () => {
    const response = await RequestUtilities.makeGetRequestWithUserAgent('', BROWSER_UA);
    expect(response.status).toBe(200);
    expect(response.data).toContain('Compete with your friends');
    expect(response.data).toContain('cta-primary');
    expect(response.data).toContain('https://itunes.apple.com/app/apple-store/id1620795451');
    expect(response.data).toContain('href="/support"');
    expect(response.data).toContain('href="/privacyPolicy"');
    expect(response.data).toContain('/stylesheets/main.css');
});

test('Stylesheet is served', async () => {
    const response = await RequestUtilities.makeGetRequestWithUserAgent('stylesheets/main.css', BROWSER_UA);
    expect(response.status).toBe(200);
    expect(response.headers['content-type']).toContain('text/css');
});

test.each([
    ['homepage', ''],
    ['support', 'support'],
    ['privacy policy', 'privacyPolicy'],
    ['join page', 'joinCompetition?competitionid=abc123&competitiontoken=tok456'],
])('Every class on the %s is styled', async (_name, url) => {
    const response = await RequestUtilities.makeGetRequestWithUserAgent(url, BROWSER_UA);
    expect(response.status).toBe(200);
    expect(unstyledClasses(response.data)).toEqual([]);
});
