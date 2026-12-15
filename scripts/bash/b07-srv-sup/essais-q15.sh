#!/bin/bash
# Question 15 : chaque extrait copié dans ~/essais/essai.sh puis lancé avec bash, dans un dossier vidé à chaque fois
for e in A B C D E F G; do
    rm -rf ~/essais && mkdir ~/essais && cd ~/essais || exit 1
    cp "/opt/scripts/essais/$e.sh" essai.sh
    echo "--- $e"
    bash essai.sh 2>&1
done
